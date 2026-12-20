/* Run in each regional DB, changing USE to LOGISTICS_CENTRAL / LOGISTICS_SOUTH when needed. */
USE LOGISTICS_NORTH;
GO
CREATE OR ALTER TRIGGER dbo.TR_ShipmentEvent_ValidateSite ON dbo.ShipmentEvent AFTER INSERT AS
BEGIN
 SET NOCOUNT ON;
 IF EXISTS (
  SELECT 1
  FROM inserted i
  JOIN dbo.Shipment s ON s.ShipmentID=i.ShipmentID
  WHERE i.SiteID NOT IN (s.OriginSiteID,s.CurrentSiteID)
    AND NOT EXISTS (
     SELECT 1 FROM LOGISTICS_CENTER.dbo.ShipmentHandover h
     WHERE h.ShipmentID=i.ShipmentID
       AND h.HandoverStatus IN ('REQUESTED','ACCEPTED')
       AND i.SiteID IN (h.FromSiteID,h.ToSiteID)
    )
 )
 BEGIN; THROW 51001, 'Event site must be the shipment origin or current responsible site.', 1; END;
END;
GO
CREATE OR ALTER VIEW dbo.vw_OverdueShipments AS
SELECT ShipmentID,CurrentSiteID,ExpectedDeliveryAt,CurrentStatus,DestinationText
FROM dbo.Shipment
WHERE ExpectedDeliveryAt<SYSUTCDATETIME() AND CurrentStatus<>'DELIVERED';
GO
CREATE OR ALTER PROCEDURE dbo.usp_CreateShipment
 @ShipmentID varchar(20), @CustomerID int, @SiteID char(3), @DestinationText nvarchar(250),
 @ExpectedDeliveryAt datetime2(0), @DeclaredWeightKg decimal(9,2)
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 BEGIN TRAN;
 INSERT dbo.Shipment(ShipmentID,CustomerID,OriginSiteID,CurrentSiteID,DestinationText,CreatedAt,ExpectedDeliveryAt,CurrentStatus,DeclaredWeightKg)
 VALUES(@ShipmentID,@CustomerID,@SiteID,@SiteID,@DestinationText,SYSUTCDATETIME(),@ExpectedDeliveryAt,'CREATED',@DeclaredWeightKg);
 INSERT dbo.ShipmentEvent(ShipmentID,SiteID,StatusCode,EventAt,Note)
 VALUES(@ShipmentID,@SiteID,'CREATED',SYSUTCDATETIME(),N'Tạo vận đơn tại site');
 COMMIT;
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_RecordShipmentEvent
 @ShipmentID varchar(20), @SiteID char(3), @StatusCode varchar(20), @Note nvarchar(300)=NULL,
 @Latitude decimal(9,6)=NULL, @Longitude decimal(9,6)=NULL, @TemperatureC decimal(5,2)=NULL
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 BEGIN TRAN;
 /* The eventing site becomes the current responsible site. For cross-site handover, call only after the receiving site accepts custody. */
 UPDATE dbo.Shipment SET CurrentSiteID=@SiteID, CurrentStatus=@StatusCode WHERE ShipmentID=@ShipmentID;
 IF @@ROWCOUNT=0 THROW 51002, 'Shipment does not exist at this site.', 1;
 INSERT dbo.ShipmentEvent(ShipmentID,SiteID,StatusCode,EventAt,Note,Latitude,Longitude,TemperatureC)
 VALUES(@ShipmentID,@SiteID,@StatusCode,SYSUTCDATETIME(),@Note,@Latitude,@Longitude,@TemperatureC);
 COMMIT;
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_UpdateDeliveryDeadline
 @ShipmentID varchar(20), @ExpectedDeliveryAt datetime2(0)
AS
BEGIN
 SET NOCOUNT ON;
 UPDATE dbo.Shipment SET ExpectedDeliveryAt=@ExpectedDeliveryAt WHERE ShipmentID=@ShipmentID;
 IF @@ROWCOUNT=0 THROW 51003, 'Shipment does not exist at this site.', 1;
END;
GO
CREATE OR ALTER PROCEDURE dbo.usp_SiteShipmentSummary AS
BEGIN
 SET NOCOUNT ON;
 SELECT CurrentSiteID,CurrentStatus,COUNT_BIG(*) ShipmentCount,
        SUM(CASE WHEN ExpectedDeliveryAt<SYSUTCDATETIME() AND CurrentStatus<>'DELIVERED' THEN 1 ELSE 0 END) OverdueCount
 FROM dbo.Shipment GROUP BY CurrentSiteID,CurrentStatus;
END;
GO
/* Example calls (uncomment and use valid sample/customer/site values):
DECLARE @ExpectedDeliveryAt datetime2(0)=DATEADD(day,2,SYSUTCDATETIME());
DECLARE @NewDeadline datetime2(0)=DATEADD(day,3,SYSUTCDATETIME());
EXEC dbo.usp_CreateShipment 'SHP-N-TEST',1,'NOR',N'Đà Nẵng',@ExpectedDeliveryAt,5.0;
EXEC dbo.usp_RecordShipmentEvent 'SHP-N-TEST','NOR','IN_TRANSIT',N'Xe rời kho',NULL,NULL,NULL;
EXEC dbo.usp_UpdateDeliveryDeadline 'SHP-N-TEST',@NewDeadline;
EXEC dbo.usp_SiteShipmentSummary;
*/
