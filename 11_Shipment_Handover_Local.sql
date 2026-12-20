/* Local single-instance handover workflow.
   The source warehouse keeps ownership while the handover is requested.
   Acceptance moves Shipment, Package, and ShipmentEvent rows in one transaction.
   Run only when all four local databases exist on this SQL Server instance.
*/
USE LOGISTICS_CENTER;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO
IF OBJECT_ID(N'dbo.ShipmentHandover', N'U') IS NULL
BEGIN
 CREATE TABLE dbo.ShipmentHandover(
  HandoverID bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_ShipmentHandover PRIMARY KEY,
  ShipmentID varchar(20) NOT NULL,
  FromSiteID char(3) NOT NULL,
  ToSiteID char(3) NOT NULL,
  StatusBeforeRequest varchar(20) NOT NULL,
  HandoverStatus varchar(20) NOT NULL CONSTRAINT DF_ShipmentHandover_Status DEFAULT 'REQUESTED',
  RequestedAt datetime2(0) NOT NULL CONSTRAINT DF_ShipmentHandover_RequestedAt DEFAULT SYSUTCDATETIME(),
  AcceptedAt datetime2(0) NULL,
  CancelledAt datetime2(0) NULL,
  RequestNote nvarchar(300) NULL,
  CancelNote nvarchar(300) NULL,
  CONSTRAINT CK_ShipmentHandover_Sites CHECK (FromSiteID<>ToSiteID),
  CONSTRAINT CK_ShipmentHandover_Status CHECK (HandoverStatus IN ('REQUESTED','ACCEPTED','CANCELLED')),
  CONSTRAINT FK_ShipmentHandover_FromSite FOREIGN KEY(FromSiteID) REFERENCES dbo.Site(SiteID),
  CONSTRAINT FK_ShipmentHandover_ToSite FOREIGN KEY(ToSiteID) REFERENCES dbo.Site(SiteID)
 );
END;
GO
IF COL_LENGTH(N'dbo.ShipmentHandover',N'CancelledAt') IS NULL
 ALTER TABLE dbo.ShipmentHandover ADD CancelledAt datetime2(0) NULL;
IF COL_LENGTH(N'dbo.ShipmentHandover',N'CancelNote') IS NULL
 ALTER TABLE dbo.ShipmentHandover ADD CancelNote nvarchar(300) NULL;
IF OBJECT_ID(N'dbo.CK_ShipmentHandover_Status',N'C') IS NOT NULL
 ALTER TABLE dbo.ShipmentHandover DROP CONSTRAINT CK_ShipmentHandover_Status;
ALTER TABLE dbo.ShipmentHandover ADD CONSTRAINT CK_ShipmentHandover_Status CHECK (HandoverStatus IN ('REQUESTED','ACCEPTED','CANCELLED'));
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'dbo.ShipmentHandover') AND name=N'UX_ShipmentHandover_OnePending')
 CREATE UNIQUE INDEX UX_ShipmentHandover_OnePending ON dbo.ShipmentHandover(ShipmentID) WHERE HandoverStatus='REQUESTED';
GO
CREATE OR ALTER PROCEDURE dbo.usp_RequestShipmentHandover
 @ShipmentID varchar(20), @ToSiteID char(3), @Note nvarchar(300)=NULL, @HandoverID bigint OUTPUT
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 BEGIN TRY
 IF @ToSiteID NOT IN ('NOR','CEN','SOU') THROW 51101, 'Target site must be a regional warehouse.', 1;

 DECLARE @Candidates TABLE(CurrentSiteID char(3) NOT NULL, CurrentStatus varchar(20) NOT NULL);
 INSERT @Candidates(CurrentSiteID,CurrentStatus)
 SELECT CurrentSiteID,CurrentStatus FROM LOGISTICS_NORTH.dbo.Shipment WHERE ShipmentID=@ShipmentID
 UNION ALL SELECT CurrentSiteID,CurrentStatus FROM LOGISTICS_CENTRAL.dbo.Shipment WHERE ShipmentID=@ShipmentID
 UNION ALL SELECT CurrentSiteID,CurrentStatus FROM LOGISTICS_SOUTH.dbo.Shipment WHERE ShipmentID=@ShipmentID;

 DECLARE @CandidateCount int, @FromSiteID char(3), @CurrentStatus varchar(20), @FromDatabase sysname;
 SELECT @CandidateCount=COUNT(*), @FromSiteID=MAX(CurrentSiteID), @CurrentStatus=MAX(CurrentStatus) FROM @Candidates;
 IF @CandidateCount<>1 THROW 51102, 'Shipment must exist in exactly one regional database.', 1;
 IF @FromSiteID=@ToSiteID THROW 51103, 'Shipment is already owned by the target site.', 1;
 IF @CurrentStatus IN ('DELIVERED','CANCELLED') THROW 51104, 'Terminal shipments cannot be handed over.', 1;
 IF EXISTS(SELECT 1 FROM dbo.ShipmentHandover WHERE ShipmentID=@ShipmentID AND HandoverStatus='REQUESTED')
  THROW 51105, 'Shipment already has a pending handover.', 1;

 SET @FromDatabase=CASE @FromSiteID WHEN 'NOR' THEN N'LOGISTICS_NORTH' WHEN 'CEN' THEN N'LOGISTICS_CENTRAL' WHEN 'SOU' THEN N'LOGISTICS_SOUTH' END;
 IF @FromDatabase IS NULL THROW 51106, 'Source site is not a regional warehouse.', 1;

 DECLARE @Rows int, @EventNote nvarchar(300);
 SET @EventNote=CONCAT(N'Yêu cầu bàn giao tới ',@ToSiteID,N'. ',COALESCE(@Note,N''));
 BEGIN TRAN;
 INSERT dbo.ShipmentHandover(ShipmentID,FromSiteID,ToSiteID,StatusBeforeRequest,RequestNote)
 VALUES(@ShipmentID,@FromSiteID,@ToSiteID,@CurrentStatus,@Note);
 SET @HandoverID=SCOPE_IDENTITY();

 DECLARE @RequestSql nvarchar(max)=N'
  IF EXISTS(SELECT 1 FROM '+QUOTENAME(@FromDatabase)+N'.dbo.TripShipment WHERE ShipmentID=@ShipmentID)
   THROW 51108, ''Shipment must be detached from TripShipment before handover.'', 1;
  UPDATE '+QUOTENAME(@FromDatabase)+N'.dbo.Shipment
  SET CurrentStatus=''IN_TRANSIT''
  WHERE ShipmentID=@ShipmentID AND CurrentSiteID=@FromSiteID AND CurrentStatus=@CurrentStatus;
  SET @Rows=@@ROWCOUNT;
  IF @Rows<>1 THROW 51107, ''Shipment changed while handover was being requested.'', 1;
  INSERT '+QUOTENAME(@FromDatabase)+N'.dbo.ShipmentEvent(ShipmentID,SiteID,StatusCode,EventAt,Note)
  VALUES(@ShipmentID,@FromSiteID,''IN_TRANSIT'',SYSUTCDATETIME(),@EventNote);';
 EXEC sys.sp_executesql @RequestSql,
  N'@ShipmentID varchar(20),@FromSiteID char(3),@CurrentStatus varchar(20),@EventNote nvarchar(300),@Rows int OUTPUT',
  @ShipmentID=@ShipmentID,@FromSiteID=@FromSiteID,@CurrentStatus=@CurrentStatus,@EventNote=@EventNote,@Rows=@Rows OUTPUT;
 COMMIT;
 SELECT @HandoverID AS HandoverID,@ShipmentID AS ShipmentID,@FromSiteID AS FromSiteID,@ToSiteID AS ToSiteID,'REQUESTED' AS HandoverStatus;
 END TRY
 BEGIN CATCH
  IF XACT_STATE()<>0 ROLLBACK;
  THROW;
 END CATCH;
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_AcceptShipmentHandover
 @HandoverID bigint, @Note nvarchar(300)=NULL
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 BEGIN TRY
 DECLARE @ShipmentID varchar(20), @FromSiteID char(3), @ToSiteID char(3), @HandoverStatus varchar(20),
         @FromDatabase sysname, @ToDatabase sysname;
 BEGIN TRAN;
 SELECT @ShipmentID=ShipmentID,@FromSiteID=FromSiteID,@ToSiteID=ToSiteID,@HandoverStatus=HandoverStatus
 FROM dbo.ShipmentHandover WITH (UPDLOCK,HOLDLOCK) WHERE HandoverID=@HandoverID;
 IF @ShipmentID IS NULL THROW 51111, 'Handover request does not exist.', 1;
 IF @HandoverStatus='ACCEPTED'
 BEGIN
  COMMIT;
  SELECT HandoverID,ShipmentID,FromSiteID,ToSiteID,HandoverStatus,AcceptedAt FROM dbo.ShipmentHandover WHERE HandoverID=@HandoverID;
  RETURN;
 END;
 IF @HandoverStatus<>'REQUESTED' THROW 51112, 'Handover request is not pending.', 1;

 SET @FromDatabase=CASE @FromSiteID WHEN 'NOR' THEN N'LOGISTICS_NORTH' WHEN 'CEN' THEN N'LOGISTICS_CENTRAL' WHEN 'SOU' THEN N'LOGISTICS_SOUTH' END;
 SET @ToDatabase=CASE @ToSiteID WHEN 'NOR' THEN N'LOGISTICS_NORTH' WHEN 'CEN' THEN N'LOGISTICS_CENTRAL' WHEN 'SOU' THEN N'LOGISTICS_SOUTH' END;
 IF @FromDatabase IS NULL OR @ToDatabase IS NULL THROW 51113, 'Handover source or target is not a regional warehouse.', 1;

 DECLARE @ReceiveNote nvarchar(300)=CONCAT(N'Kho ',@ToSiteID,N' xác nhận tiếp nhận. ',COALESCE(@Note,N''));
 DECLARE @AcceptSql nvarchar(max)=N'
  IF NOT EXISTS(SELECT 1 FROM '+QUOTENAME(@FromDatabase)+N'.dbo.Shipment WHERE ShipmentID=@ShipmentID AND CurrentSiteID=@FromSiteID AND CurrentStatus=''IN_TRANSIT'')
   THROW 51114, ''Source shipment is missing or is not in transit.'', 1;
  IF EXISTS(SELECT 1 FROM '+QUOTENAME(@FromDatabase)+N'.dbo.TripShipment WHERE ShipmentID=@ShipmentID)
   THROW 51115, ''Shipment must be detached from TripShipment before handover.'', 1;
  IF EXISTS(SELECT 1 FROM '+QUOTENAME(@ToDatabase)+N'.dbo.Shipment WHERE ShipmentID=@ShipmentID)
   THROW 51116, ''Target site already contains this shipment.'', 1;
  INSERT '+QUOTENAME(@ToDatabase)+N'.dbo.Shipment(ShipmentID,CustomerID,OriginSiteID,CurrentSiteID,DestinationText,CreatedAt,ExpectedDeliveryAt,CurrentStatus,DeclaredWeightKg)
  SELECT ShipmentID,CustomerID,OriginSiteID,@ToSiteID,DestinationText,CreatedAt,ExpectedDeliveryAt,''RECEIVED'',DeclaredWeightKg
  FROM '+QUOTENAME(@FromDatabase)+N'.dbo.Shipment WHERE ShipmentID=@ShipmentID;
  INSERT '+QUOTENAME(@ToDatabase)+N'.dbo.Package(PackageID,ShipmentID,WeightKg,Description)
  SELECT PackageID,ShipmentID,WeightKg,Description FROM '+QUOTENAME(@FromDatabase)+N'.dbo.Package WHERE ShipmentID=@ShipmentID;
  INSERT '+QUOTENAME(@ToDatabase)+N'.dbo.ShipmentEvent(ShipmentID,SiteID,StatusCode,EventAt,Note,Latitude,Longitude,TemperatureC)
  SELECT ShipmentID,SiteID,StatusCode,EventAt,Note,Latitude,Longitude,TemperatureC
  FROM '+QUOTENAME(@FromDatabase)+N'.dbo.ShipmentEvent WHERE ShipmentID=@ShipmentID;
  INSERT '+QUOTENAME(@ToDatabase)+N'.dbo.ShipmentEvent(ShipmentID,SiteID,StatusCode,EventAt,Note)
  VALUES(@ShipmentID,@ToSiteID,''RECEIVED'',SYSUTCDATETIME(),@ReceiveNote);
  DELETE FROM '+QUOTENAME(@FromDatabase)+N'.dbo.Package WHERE ShipmentID=@ShipmentID;
  DELETE FROM '+QUOTENAME(@FromDatabase)+N'.dbo.ShipmentEvent WHERE ShipmentID=@ShipmentID;
  DELETE FROM '+QUOTENAME(@FromDatabase)+N'.dbo.Shipment WHERE ShipmentID=@ShipmentID;';
 EXEC sys.sp_executesql @AcceptSql,
  N'@ShipmentID varchar(20),@FromSiteID char(3),@ToSiteID char(3),@ReceiveNote nvarchar(300)',
  @ShipmentID=@ShipmentID,@FromSiteID=@FromSiteID,@ToSiteID=@ToSiteID,
  @ReceiveNote=@ReceiveNote;
 UPDATE dbo.ShipmentHandover SET HandoverStatus='ACCEPTED',AcceptedAt=SYSUTCDATETIME() WHERE HandoverID=@HandoverID;
 COMMIT;
 SELECT HandoverID,ShipmentID,FromSiteID,ToSiteID,HandoverStatus,AcceptedAt FROM dbo.ShipmentHandover WHERE HandoverID=@HandoverID;
 END TRY
 BEGIN CATCH
  IF XACT_STATE()<>0 ROLLBACK;
  THROW;
 END CATCH;
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_CancelShipmentHandover
 @HandoverID bigint, @Note nvarchar(300)=NULL
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 BEGIN TRY
 DECLARE @ShipmentID varchar(20), @FromSiteID char(3), @StatusBeforeRequest varchar(20),
         @HandoverStatus varchar(20), @FromDatabase sysname;
 BEGIN TRAN;
 SELECT @ShipmentID=ShipmentID,@FromSiteID=FromSiteID,@StatusBeforeRequest=StatusBeforeRequest,@HandoverStatus=HandoverStatus
 FROM dbo.ShipmentHandover WITH (UPDLOCK,HOLDLOCK) WHERE HandoverID=@HandoverID;
 IF @ShipmentID IS NULL THROW 51121, 'Handover request does not exist.', 1;
 IF @HandoverStatus='CANCELLED'
 BEGIN
  COMMIT;
  SELECT HandoverID,ShipmentID,FromSiteID,ToSiteID,HandoverStatus,CancelledAt,CancelNote FROM dbo.ShipmentHandover WHERE HandoverID=@HandoverID;
  RETURN;
 END;
 IF @HandoverStatus<>'REQUESTED' THROW 51122, 'Only a pending handover can be cancelled.', 1;
 SET @FromDatabase=CASE @FromSiteID WHEN 'NOR' THEN N'LOGISTICS_NORTH' WHEN 'CEN' THEN N'LOGISTICS_CENTRAL' WHEN 'SOU' THEN N'LOGISTICS_SOUTH' END;
 IF @FromDatabase IS NULL THROW 51123, 'Source site is not a regional warehouse.', 1;
 DECLARE @EventNote nvarchar(300)=CONCAT(N'Đã hủy yêu cầu bàn giao. ',COALESCE(@Note,N''));
 DECLARE @CancelSql nvarchar(max)=N'
  UPDATE '+QUOTENAME(@FromDatabase)+N'.dbo.Shipment
  SET CurrentStatus=@StatusBeforeRequest
  WHERE ShipmentID=@ShipmentID AND CurrentSiteID=@FromSiteID AND CurrentStatus=''IN_TRANSIT'';
  IF @@ROWCOUNT<>1 THROW 51124, ''Source shipment cannot be restored after handover cancellation.'', 1;
  INSERT '+QUOTENAME(@FromDatabase)+N'.dbo.ShipmentEvent(ShipmentID,SiteID,StatusCode,EventAt,Note)
  VALUES(@ShipmentID,@FromSiteID,@StatusBeforeRequest,SYSUTCDATETIME(),@EventNote);';
 EXEC sys.sp_executesql @CancelSql,
  N'@ShipmentID varchar(20),@FromSiteID char(3),@StatusBeforeRequest varchar(20),@EventNote nvarchar(300)',
  @ShipmentID=@ShipmentID,@FromSiteID=@FromSiteID,@StatusBeforeRequest=@StatusBeforeRequest,
  @EventNote=@EventNote;
 UPDATE dbo.ShipmentHandover SET HandoverStatus='CANCELLED',CancelledAt=SYSUTCDATETIME(),CancelNote=@Note WHERE HandoverID=@HandoverID;
 COMMIT;
 SELECT HandoverID,ShipmentID,FromSiteID,ToSiteID,HandoverStatus,CancelledAt,CancelNote FROM dbo.ShipmentHandover WHERE HandoverID=@HandoverID;
 END TRY
 BEGIN CATCH
  IF XACT_STATE()<>0 ROLLBACK;
  THROW;
 END CATCH;
END;
GO
