/* Simulate an external carrier/marketplace posting JSON shipment messages.
   Run after 01-03 and the local schema/seed scripts. Apply logic stays in SQL. */
USE LOGISTICS_CENTER;
GO
IF OBJECT_ID(N'dbo.ExternalShipmentInbox',N'U') IS NULL
BEGIN
 CREATE TABLE dbo.ExternalShipmentInbox(
  InboxID bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_ExternalShipmentInbox PRIMARY KEY,
  PartnerCode varchar(40) NOT NULL,
  MessageID varchar(80) NOT NULL,
  PayloadJson nvarchar(max) NOT NULL,
  ReceivedAtUtc datetime2(0) NOT NULL CONSTRAINT DF_ExternalShipmentInbox_Received DEFAULT SYSUTCDATETIME(),
  ProcessStatus varchar(12) NOT NULL CONSTRAINT DF_ExternalShipmentInbox_Status DEFAULT 'PENDING',
  ProcessedAtUtc datetime2(0) NULL,
  ResultMessage nvarchar(1000) NULL,
  CONSTRAINT UQ_ExternalShipmentInbox_PartnerMessage UNIQUE(PartnerCode,MessageID),
  CONSTRAINT CK_ExternalShipmentInbox_Json CHECK(ISJSON(PayloadJson)=1),
  CONSTRAINT CK_ExternalShipmentInbox_Status CHECK(ProcessStatus IN('PENDING','PROCESSING','APPLIED','REJECTED'))
 );
 CREATE INDEX IX_ExternalShipmentInbox_Status ON dbo.ExternalShipmentInbox(ProcessStatus,InboxID);
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_ReceiveExternalShipmentMessage
 @PartnerCode varchar(40),@MessageID varchar(80),@PayloadJson nvarchar(max)
AS
BEGIN
 SET NOCOUNT ON;
 IF NULLIF(LTRIM(RTRIM(@PartnerCode)),'') IS NULL THROW 51201,'PartnerCode is required.',1;
 IF NULLIF(LTRIM(RTRIM(@MessageID)),'') IS NULL THROW 51202,'MessageID is required.',1;
 IF ISJSON(@PayloadJson)<>1 THROW 51203,'Payload must be valid JSON.',1;
 BEGIN TRY
  INSERT dbo.ExternalShipmentInbox(PartnerCode,MessageID,PayloadJson) VALUES(@PartnerCode,@MessageID,@PayloadJson);
 END TRY
 BEGIN CATCH
  IF ERROR_NUMBER()<>2627 AND ERROR_NUMBER()<>2601 THROW;
 END CATCH;
 SELECT InboxID,PartnerCode,MessageID,ProcessStatus,ReceivedAtUtc
 FROM dbo.ExternalShipmentInbox WHERE PartnerCode=@PartnerCode AND MessageID=@MessageID;
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_ProcessExternalShipmentInbox @BatchSize int=100
AS
BEGIN
 SET NOCOUNT ON;
 IF @BatchSize<1 OR @BatchSize>1000 THROW 51204,'BatchSize must be between 1 and 1000.',1;
 DECLARE @Work TABLE(InboxID bigint PRIMARY KEY,PayloadJson nvarchar(max));
 BEGIN TRAN;
 ;WITH Pending AS(
  SELECT TOP(@BatchSize) InboxID,PayloadJson,ProcessStatus FROM dbo.ExternalShipmentInbox WITH(UPDLOCK,READPAST,ROWLOCK)
  WHERE ProcessStatus='PENDING' ORDER BY InboxID
 )
 UPDATE Pending SET ProcessStatus='PROCESSING'
 OUTPUT inserted.InboxID,inserted.PayloadJson INTO @Work;
 COMMIT;

 DECLARE @InboxID bigint,@Payload nvarchar(max),@PartnerCode varchar(40),@MessageID varchar(80),
  @ShipmentID varchar(20),@CustomerID int,@OriginSiteID char(3),@CurrentSiteID char(3),
  @DestinationText nvarchar(250),@CreatedText varchar(40),@ExpectedText varchar(40),
  @StatusCode varchar(20),@DeclaredWeightKg decimal(9,2),@PackageID varchar(24),
  @PackageWeightKg decimal(9,2),@PackageDescription nvarchar(200),@EventText varchar(40),
  @EventNote nvarchar(300),@CreatedAt datetime2(0),@ExpectedAt datetime2(0),@EventAt datetime2(0),
  @DatabaseName sysname,@Sql nvarchar(max),@Applied int=0,@Rejected int=0;
 DECLARE inbox CURSOR LOCAL FAST_FORWARD FOR SELECT InboxID,PayloadJson FROM @Work ORDER BY InboxID;
 OPEN inbox; FETCH NEXT FROM inbox INTO @InboxID,@Payload;
 WHILE @@FETCH_STATUS=0
 BEGIN
  SELECT @PartnerCode=PartnerCode,@MessageID=MessageID FROM dbo.ExternalShipmentInbox WHERE InboxID=@InboxID;
  BEGIN TRY
   SELECT @ShipmentID=ShipmentID,@CustomerID=CustomerID,@OriginSiteID=OriginSiteID,
    @CurrentSiteID=CurrentSiteID,@DestinationText=DestinationText,@CreatedText=CreatedAtUtc,
    @ExpectedText=ExpectedDeliveryAtUtc,@StatusCode=StatusCode,@DeclaredWeightKg=DeclaredWeightKg,
    @PackageID=PackageID,@PackageWeightKg=PackageWeightKg,@PackageDescription=PackageDescription,
    @EventText=EventAtUtc,@EventNote=EventNote
   FROM OPENJSON(@Payload) WITH(
    ShipmentID varchar(20) '$.shipmentId',CustomerID int '$.customerId',
    OriginSiteID char(3) '$.originSiteId',CurrentSiteID char(3) '$.currentSiteId',
    DestinationText nvarchar(250) '$.destination',CreatedAtUtc varchar(40) '$.createdAtUtc',
    ExpectedDeliveryAtUtc varchar(40) '$.expectedDeliveryAtUtc',StatusCode varchar(20) '$.statusCode',
    DeclaredWeightKg decimal(9,2) '$.declaredWeightKg',PackageID varchar(24) '$.packageId',
    PackageWeightKg decimal(9,2) '$.packageWeightKg',PackageDescription nvarchar(200) '$.packageDescription',
    EventAtUtc varchar(40) '$.eventAtUtc',EventNote nvarchar(300) '$.eventNote');
   SET @CreatedAt=TRY_CONVERT(datetime2(0),@CreatedText,126);
   SET @ExpectedAt=TRY_CONVERT(datetime2(0),@ExpectedText,126);
   SET @EventAt=TRY_CONVERT(datetime2(0),@EventText,126);
   SET @DatabaseName=CASE @CurrentSiteID WHEN 'NOR' THEN N'LOGISTICS_NORTH' WHEN 'CEN' THEN N'LOGISTICS_CENTRAL' WHEN 'SOU' THEN N'LOGISTICS_SOUTH' END;
   IF @DatabaseName IS NULL THROW 51205,'currentSiteId must be NOR, CEN, or SOU.',1;
   IF NULLIF(@ShipmentID,'') IS NULL OR @CustomerID IS NULL OR @OriginSiteID IS NULL OR
      @DestinationText IS NULL OR @CreatedAt IS NULL OR @ExpectedAt IS NULL OR @EventAt IS NULL OR
      @StatusCode IS NULL OR @DeclaredWeightKg IS NULL OR @DeclaredWeightKg<=0
     THROW 51206,'Required fields are missing or dates/weight are invalid.',1;
   IF @CurrentSiteID<>@OriginSiteID THROW 51207,'Cross-site ownership changes require the handover workflow.',1;
   IF (@PackageID IS NULL AND @PackageWeightKg IS NOT NULL) OR (@PackageID IS NOT NULL AND ISNULL(@PackageWeightKg,0)<=0)
     THROW 51208,'PackageID and positive PackageWeightKg must be supplied together.',1;

   BEGIN TRAN;
   SET @Sql=N'
    IF NOT EXISTS(SELECT 1 FROM '+QUOTENAME(@DatabaseName)+N'.dbo.Site WHERE SiteID=@CurrentSiteID AND IsActive=1)
     THROW 51209,''Target site is missing or inactive.'',1;
    IF NOT EXISTS(SELECT 1 FROM '+QUOTENAME(@DatabaseName)+N'.dbo.Customer WHERE CustomerID=@CustomerID)
     THROW 51210,''CustomerID is not present in the regional reference data.'',1;
    IF NOT EXISTS(SELECT 1 FROM '+QUOTENAME(@DatabaseName)+N'.dbo.StatusType WHERE StatusCode=@StatusCode)
     THROW 51211,''StatusCode is not recognized.'',1;
    IF EXISTS(SELECT 1 FROM LOGISTICS_NORTH.dbo.Shipment WHERE ShipmentID=@ShipmentID)
       OR EXISTS(SELECT 1 FROM LOGISTICS_CENTRAL.dbo.Shipment WHERE ShipmentID=@ShipmentID)
       OR EXISTS(SELECT 1 FROM LOGISTICS_SOUTH.dbo.Shipment WHERE ShipmentID=@ShipmentID)
    BEGIN
     IF NOT EXISTS(SELECT 1 FROM '+QUOTENAME(@DatabaseName)+N'.dbo.Shipment WHERE ShipmentID=@ShipmentID)
      THROW 51212,''Shipment already belongs to another site; use handover.'',1;
     UPDATE '+QUOTENAME(@DatabaseName)+N'.dbo.Shipment
      SET CurrentStatus=@StatusCode,ExpectedDeliveryAt=@ExpectedAt,DestinationText=@DestinationText
      WHERE ShipmentID=@ShipmentID;
    END
    ELSE
     INSERT '+QUOTENAME(@DatabaseName)+N'.dbo.Shipment(ShipmentID,CustomerID,OriginSiteID,CurrentSiteID,DestinationText,CreatedAt,ExpectedDeliveryAt,CurrentStatus,DeclaredWeightKg)
      VALUES(@ShipmentID,@CustomerID,@OriginSiteID,@CurrentSiteID,@DestinationText,@CreatedAt,@ExpectedAt,@StatusCode,@DeclaredWeightKg);
    IF @PackageID IS NOT NULL AND NOT EXISTS(SELECT 1 FROM '+QUOTENAME(@DatabaseName)+N'.dbo.Package WHERE PackageID=@PackageID)
     INSERT '+QUOTENAME(@DatabaseName)+N'.dbo.Package(PackageID,ShipmentID,WeightKg,Description) VALUES(@PackageID,@ShipmentID,@PackageWeightKg,@PackageDescription);
    INSERT '+QUOTENAME(@DatabaseName)+N'.dbo.ShipmentEvent(ShipmentID,SiteID,StatusCode,EventAt,Note)
     VALUES(@ShipmentID,@CurrentSiteID,@StatusCode,@EventAt,@EventNote);';
   EXEC sys.sp_executesql @Sql,
    N'@ShipmentID varchar(20),@CustomerID int,@OriginSiteID char(3),@CurrentSiteID char(3),@DestinationText nvarchar(250),@CreatedAt datetime2(0),@ExpectedAt datetime2(0),@StatusCode varchar(20),@DeclaredWeightKg decimal(9,2),@PackageID varchar(24),@PackageWeightKg decimal(9,2),@PackageDescription nvarchar(200),@EventAt datetime2(0),@EventNote nvarchar(300)',
    @ShipmentID=@ShipmentID,@CustomerID=@CustomerID,@OriginSiteID=@OriginSiteID,@CurrentSiteID=@CurrentSiteID,
    @DestinationText=@DestinationText,@CreatedAt=@CreatedAt,@ExpectedAt=@ExpectedAt,@StatusCode=@StatusCode,
    @DeclaredWeightKg=@DeclaredWeightKg,@PackageID=@PackageID,@PackageWeightKg=@PackageWeightKg,
    @PackageDescription=@PackageDescription,@EventAt=@EventAt,@EventNote=@EventNote;
   COMMIT;
   UPDATE dbo.ExternalShipmentInbox SET ProcessStatus='APPLIED',ProcessedAtUtc=SYSUTCDATETIME(),
    ResultMessage=CONCAT(N'Applied shipment ',@ShipmentID,' at ',@CurrentSiteID) WHERE InboxID=@InboxID;
   SET @Applied+=1;
  END TRY
  BEGIN CATCH
   IF XACT_STATE()<>0 ROLLBACK;
   UPDATE dbo.ExternalShipmentInbox SET ProcessStatus='REJECTED',ProcessedAtUtc=SYSUTCDATETIME(),
    ResultMessage=LEFT(ERROR_MESSAGE(),1000) WHERE InboxID=@InboxID;
   SET @Rejected+=1;
  END CATCH;
  FETCH NEXT FROM inbox INTO @InboxID,@Payload;
 END;
 CLOSE inbox; DEALLOCATE inbox;
 SELECT @Applied AS AppliedMessages,@Rejected AS RejectedMessages;
END;
GO
/* Demo payloads sent by an imaginary marketplace/carrier API. Dates are UTC ISO-8601. */
EXEC dbo.usp_ReceiveExternalShipmentMessage 'MARKETPLACE_A','MSG-2026-001',N'{"shipmentId":"EXT-N-2026-001","customerId":1,"originSiteId":"NOR","currentSiteId":"NOR","destination":"Hải Phòng","createdAtUtc":"2026-12-20T03:00:00","expectedDeliveryAtUtc":"2026-12-22T10:00:00","statusCode":"CREATED","declaredWeightKg":4.80,"packageId":"EXT-PKG-001","packageWeightKg":4.80,"packageDescription":"Đơn hàng marketplace","eventAtUtc":"2026-12-20T03:00:05","eventNote":"Đơn mới nhận từ Marketplace A"}';
EXEC dbo.usp_ReceiveExternalShipmentMessage 'MARKETPLACE_A','MSG-2026-002',N'{"shipmentId":"EXT-C-2026-002","customerId":2,"originSiteId":"CEN","currentSiteId":"CEN","destination":"Quảng Ngãi","createdAtUtc":"2026-12-20T03:05:00","expectedDeliveryAtUtc":"2026-12-20T03:30:00","statusCode":"IN_TRANSIT","declaredWeightKg":2.25,"packageId":"EXT-PKG-002","packageWeightKg":2.25,"packageDescription":"Hồ sơ chuyển phát","eventAtUtc":"2026-12-20T03:05:10","eventNote":"Đối tác xác nhận hàng đang vận chuyển"}';
EXEC dbo.usp_ReceiveExternalShipmentMessage 'MARKETPLACE_A','MSG-2026-003',N'{"shipmentId":"EXT-N-BAD-003","customerId":999,"originSiteId":"NOR","currentSiteId":"NOR","destination":"Hà Nội","createdAtUtc":"2026-12-20T03:10:00","expectedDeliveryAtUtc":"2026-12-21T10:00:00","statusCode":"CREATED","declaredWeightKg":1.00,"eventAtUtc":"2026-12-20T03:10:10","eventNote":"Dữ liệu sai CustomerID để demo reject"}';
EXEC dbo.usp_ProcessExternalShipmentInbox @BatchSize=20;
SELECT InboxID,PartnerCode,MessageID,ProcessStatus,ResultMessage FROM dbo.ExternalShipmentInbox ORDER BY InboxID;
SELECT 'NORTH' AS SiteName,ShipmentID,CurrentStatus FROM LOGISTICS_NORTH.dbo.Shipment WHERE ShipmentID LIKE 'EXT-%'
UNION ALL SELECT 'CENTRAL',ShipmentID,CurrentStatus FROM LOGISTICS_CENTRAL.dbo.Shipment WHERE ShipmentID LIKE 'EXT-%';
GO
