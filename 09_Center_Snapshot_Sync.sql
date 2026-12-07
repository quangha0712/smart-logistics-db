/* Run in LOGISTICS_CENTER after configuring LS_NORTH, LS_CENTRAL, LS_SOUTH.
   One-way report snapshot refresh: regional operational databases remain write owners.
   This is a simple SQL pull sync, not SQL Server replication and not a distributed transaction.
*/
USE LOGISTICS_CENTER;
GO
CREATE OR ALTER PROCEDURE dbo.usp_RefreshShipmentSnapshot
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 CREATE TABLE #Incoming(
  ShipmentID varchar(20) NOT NULL PRIMARY KEY, CustomerID int NOT NULL,
  OriginSiteID char(3) NOT NULL, CurrentSiteID char(3) NOT NULL,
  DestinationText nvarchar(250) NOT NULL, CreatedAt datetime2(0) NOT NULL,
  ExpectedDeliveryAt datetime2(0) NOT NULL, CurrentStatus varchar(20) NOT NULL,
  DeclaredWeightKg decimal(9,2) NOT NULL);
 INSERT #Incoming
 SELECT ShipmentID,CustomerID,OriginSiteID,CurrentSiteID,DestinationText,CreatedAt,ExpectedDeliveryAt,CurrentStatus,DeclaredWeightKg
 FROM [LS_NORTH].[LOGISTICS_NORTH].[dbo].[Shipment]
 UNION ALL SELECT ShipmentID,CustomerID,OriginSiteID,CurrentSiteID,DestinationText,CreatedAt,ExpectedDeliveryAt,CurrentStatus,DeclaredWeightKg
 FROM [LS_CENTRAL].[LOGISTICS_CENTRAL].[dbo].[Shipment]
 UNION ALL SELECT ShipmentID,CustomerID,OriginSiteID,CurrentSiteID,DestinationText,CreatedAt,ExpectedDeliveryAt,CurrentStatus,DeclaredWeightKg
 FROM [LS_SOUTH].[LOGISTICS_SOUTH].[dbo].[Shipment];
 BEGIN TRAN;
 UPDATE target SET CustomerID=src.CustomerID,OriginSiteID=src.OriginSiteID,CurrentSiteID=src.CurrentSiteID,
  DestinationText=src.DestinationText,CreatedAt=src.CreatedAt,ExpectedDeliveryAt=src.ExpectedDeliveryAt,
  CurrentStatus=src.CurrentStatus,DeclaredWeightKg=src.DeclaredWeightKg
 FROM dbo.Shipment target JOIN #Incoming src ON src.ShipmentID=target.ShipmentID;
 INSERT dbo.Shipment(ShipmentID,CustomerID,OriginSiteID,CurrentSiteID,DestinationText,CreatedAt,ExpectedDeliveryAt,CurrentStatus,DeclaredWeightKg)
 SELECT src.ShipmentID,src.CustomerID,src.OriginSiteID,src.CurrentSiteID,src.DestinationText,src.CreatedAt,src.ExpectedDeliveryAt,src.CurrentStatus,src.DeclaredWeightKg
 FROM #Incoming src WHERE NOT EXISTS(SELECT 1 FROM dbo.Shipment target WHERE target.ShipmentID=src.ShipmentID);
 COMMIT;
 SELECT COUNT_BIG(*) AS SnapshotShipmentRows, SYSUTCDATETIME() AS RefreshedAtUtc FROM dbo.Shipment;
END;
GO
/* Run on demand, or create a SQL Server Agent job to run every 1–5 minutes in the demo:
EXEC dbo.usp_RefreshShipmentSnapshot;
*/
