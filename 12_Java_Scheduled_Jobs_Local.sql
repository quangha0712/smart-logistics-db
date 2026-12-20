/* Java job runner control plane. Run in LOGISTICS_CENTER after the local schema,
   seed, handover, programmability, and snapshot procedure have been installed. */
USE LOGISTICS_CENTER;
GO
IF OBJECT_ID('dbo.JobDefinition','U') IS NULL
BEGIN
 CREATE TABLE dbo.JobDefinition(
  JobCode varchar(40) NOT NULL CONSTRAINT PK_JobDefinition PRIMARY KEY,
  JobName nvarchar(120) NOT NULL,
  ProcedureName sysname NOT NULL,
  IntervalSeconds int NOT NULL CONSTRAINT CK_JobDefinition_Interval CHECK(IntervalSeconds>=5),
  IsEnabled bit NOT NULL CONSTRAINT DF_JobDefinition_Enabled DEFAULT(1),
  NextRunAtUtc datetime2(0) NOT NULL,
  ModifiedAtUtc datetime2(0) NOT NULL CONSTRAINT DF_JobDefinition_Modified DEFAULT(SYSUTCDATETIME())
 );
END;
IF OBJECT_ID('dbo.JobQueue','U') IS NULL
BEGIN
 CREATE TABLE dbo.JobQueue(
  JobQueueID bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_JobQueue PRIMARY KEY,
  JobCode varchar(40) NOT NULL,
  ScheduledForUtc datetime2(0) NOT NULL,
  Status varchar(12) NOT NULL CONSTRAINT DF_JobQueue_Status DEFAULT('PENDING'),
  Attempt int NOT NULL CONSTRAINT DF_JobQueue_Attempt DEFAULT(0),
  WorkerID varchar(100) NULL,
  LeaseUntilUtc datetime2(0) NULL,
  CreatedAtUtc datetime2(0) NOT NULL CONSTRAINT DF_JobQueue_Created DEFAULT(SYSUTCDATETIME()),
  StartedAtUtc datetime2(0) NULL,
  FinishedAtUtc datetime2(0) NULL,
  ResultNote nvarchar(1000) NULL,
  CONSTRAINT FK_JobQueue_Definition FOREIGN KEY(JobCode) REFERENCES dbo.JobDefinition(JobCode),
  CONSTRAINT CK_JobQueue_Status CHECK(Status IN('PENDING','RUNNING','SUCCEEDED','FAILED')),
  CONSTRAINT UQ_JobQueue_Occurrence UNIQUE(JobCode,ScheduledForUtc)
 );
 CREATE INDEX IX_JobQueue_Claim ON dbo.JobQueue(Status,LeaseUntilUtc,ScheduledForUtc,JobQueueID);
END;
IF OBJECT_ID('dbo.ShipmentAlert','U') IS NULL
BEGIN
 CREATE TABLE dbo.ShipmentAlert(
  ShipmentID varchar(20) NOT NULL CONSTRAINT PK_ShipmentAlert PRIMARY KEY,
  AlertType varchar(30) NOT NULL,
  DetectedAtUtc datetime2(0) NOT NULL,
  LastSeenAtUtc datetime2(0) NOT NULL,
  IsActive bit NOT NULL,
  ResolvedAtUtc datetime2(0) NULL
 );
 CREATE INDEX IX_ShipmentAlert_Active ON dbo.ShipmentAlert(IsActive,AlertType);
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_EnqueueDueJobs
AS
BEGIN
 SET NOCOUNT ON;
 DECLARE @Now datetime2(0)=SYSUTCDATETIME();
 BEGIN TRAN;
 ;WITH Due AS(
  SELECT JobCode,NextRunAtUtc
  FROM dbo.JobDefinition WITH(UPDLOCK,READPAST,ROWLOCK)
  WHERE IsEnabled=1 AND NextRunAtUtc<=@Now
 )
 INSERT dbo.JobQueue(JobCode,ScheduledForUtc)
 SELECT JobCode,NextRunAtUtc FROM Due;
 UPDATE dbo.JobDefinition SET NextRunAtUtc=DATEADD(second,IntervalSeconds,@Now),ModifiedAtUtc=@Now
 WHERE IsEnabled=1 AND NextRunAtUtc<=@Now;
 COMMIT;
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_ClaimNextJob @WorkerID varchar(100)
AS
BEGIN
 SET NOCOUNT ON;
 DECLARE @Claimed TABLE(JobQueueID bigint,JobCode varchar(40),ScheduledForUtc datetime2(0));
 BEGIN TRAN;
 ;WITH Candidate AS(
  SELECT TOP(1) * FROM dbo.JobQueue WITH(UPDLOCK,READPAST,ROWLOCK)
  WHERE Status='PENDING' OR (Status='RUNNING' AND LeaseUntilUtc<SYSUTCDATETIME())
  ORDER BY ScheduledForUtc,JobQueueID
 )
 UPDATE Candidate SET Status='RUNNING',WorkerID=@WorkerID,Attempt=Attempt+1,
  LeaseUntilUtc=DATEADD(minute,10,SYSUTCDATETIME()),StartedAtUtc=SYSUTCDATETIME()
 OUTPUT inserted.JobQueueID,inserted.JobCode,inserted.ScheduledForUtc INTO @Claimed;
 COMMIT;
 SELECT JobQueueID,JobCode,ScheduledForUtc FROM @Claimed;
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_CompleteJob
 @JobQueueID bigint,@WorkerID varchar(100),@ResultNote nvarchar(1000)=NULL
AS
BEGIN
 SET NOCOUNT ON;
 UPDATE dbo.JobQueue SET Status='SUCCEEDED',FinishedAtUtc=SYSUTCDATETIME(),LeaseUntilUtc=NULL,ResultNote=@ResultNote
 WHERE JobQueueID=@JobQueueID AND Status='RUNNING' AND WorkerID=@WorkerID;
 IF @@ROWCOUNT=0 THROW 51001,'Job claim is missing or owned by another worker.',1;
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_FailJob
 @JobQueueID bigint,@WorkerID varchar(100),@ErrorMessage nvarchar(1000)
AS
BEGIN
 SET NOCOUNT ON;
 UPDATE dbo.JobQueue SET Status='FAILED',FinishedAtUtc=SYSUTCDATETIME(),LeaseUntilUtc=NULL,ResultNote=@ErrorMessage
 WHERE JobQueueID=@JobQueueID AND Status='RUNNING' AND WorkerID=@WorkerID;
 IF @@ROWCOUNT=0 THROW 51002,'Job claim is missing or owned by another worker.',1;
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_ScanOverdueShipmentAlerts
AS
BEGIN
 SET NOCOUNT ON;
 DECLARE @Now datetime2(0)=SYSUTCDATETIME();
 CREATE TABLE #Overdue(ShipmentID varchar(20) NOT NULL PRIMARY KEY);
 INSERT #Overdue(ShipmentID)
 SELECT ShipmentID FROM LOGISTICS_NORTH.dbo.Shipment
 WHERE ExpectedDeliveryAt<@Now AND CurrentStatus NOT IN('DELIVERED','CANCELLED')
 UNION SELECT ShipmentID FROM LOGISTICS_CENTRAL.dbo.Shipment
 WHERE ExpectedDeliveryAt<@Now AND CurrentStatus NOT IN('DELIVERED','CANCELLED')
 UNION SELECT ShipmentID FROM LOGISTICS_SOUTH.dbo.Shipment
 WHERE ExpectedDeliveryAt<@Now AND CurrentStatus NOT IN('DELIVERED','CANCELLED');
 BEGIN TRAN;
 UPDATE a SET IsActive=1,LastSeenAtUtc=@Now,ResolvedAtUtc=NULL
 FROM dbo.ShipmentAlert a JOIN #Overdue o ON o.ShipmentID=a.ShipmentID;
 INSERT dbo.ShipmentAlert(ShipmentID,AlertType,DetectedAtUtc,LastSeenAtUtc,IsActive)
 SELECT o.ShipmentID,'OVERDUE',@Now,@Now,1 FROM #Overdue o
 WHERE NOT EXISTS(SELECT 1 FROM dbo.ShipmentAlert a WITH(UPDLOCK,HOLDLOCK) WHERE a.ShipmentID=o.ShipmentID);
 UPDATE a SET IsActive=0,ResolvedAtUtc=@Now
 FROM dbo.ShipmentAlert a WHERE a.IsActive=1
  AND NOT EXISTS(SELECT 1 FROM #Overdue o WHERE o.ShipmentID=a.ShipmentID);
 COMMIT;
 SELECT COUNT_BIG(*) AS ActiveOverdueAlerts,@Now AS ScannedAtUtc FROM dbo.ShipmentAlert WHERE IsActive=1;
END;
GO
MERGE dbo.JobDefinition AS target
USING (VALUES
 ('REFRESH_SNAPSHOT','Làm mới snapshot báo cáo','usp_RefreshShipmentSnapshot',60),
 ('SCAN_OVERDUE','Quét cảnh báo vận đơn quá hạn','usp_ScanOverdueShipmentAlerts',30)
) AS src(JobCode,JobName,ProcedureName,IntervalSeconds)
ON target.JobCode=src.JobCode
WHEN MATCHED THEN UPDATE SET JobName=src.JobName,ProcedureName=src.ProcedureName,IntervalSeconds=src.IntervalSeconds
WHEN NOT MATCHED THEN INSERT(JobCode,JobName,ProcedureName,IntervalSeconds,NextRunAtUtc)
 VALUES(src.JobCode,src.JobName,src.ProcedureName,src.IntervalSeconds,SYSUTCDATETIME());
GO
PRINT 'Java scheduled job tables and procedures are ready.';
