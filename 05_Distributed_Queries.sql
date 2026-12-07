/* Run on CENTER after configuring Linked Servers. Replace aliases if needed. */
-- Q1: Global active/delayed shipments (selection/projection pushed to each site).
SELECT 'NOR' AS SiteID, ShipmentID, CurrentStatus, ExpectedDeliveryAt, DestinationText
FROM [LS_NORTH].[LOGISTICS_NORTH].[dbo].[Shipment] WHERE CurrentStatus IN ('IN_TRANSIT','DELAYED','AT_HUB')
UNION ALL
SELECT 'CEN', ShipmentID, CurrentStatus, ExpectedDeliveryAt, DestinationText
FROM [LS_CENTRAL].[LOGISTICS_CENTRAL].[dbo].[Shipment] WHERE CurrentStatus IN ('IN_TRANSIT','DELAYED','AT_HUB')
UNION ALL
SELECT 'SOU', ShipmentID, CurrentStatus, ExpectedDeliveryAt, DestinationText
FROM [LS_SOUTH].[LOGISTICS_SOUTH].[dbo].[Shipment] WHERE CurrentStatus IN ('IN_TRANSIT','DELAYED','AT_HUB');
GO
-- Q2: Overdue shipments by site.
SELECT 'NOR' SiteID, COUNT_BIG(*) OverdueCount FROM [LS_NORTH].[LOGISTICS_NORTH].[dbo].[Shipment] WHERE ExpectedDeliveryAt<SYSUTCDATETIME() AND CurrentStatus<>'DELIVERED'
UNION ALL SELECT 'CEN', COUNT_BIG(*) FROM [LS_CENTRAL].[LOGISTICS_CENTRAL].[dbo].[Shipment] WHERE ExpectedDeliveryAt<SYSUTCDATETIME() AND CurrentStatus<>'DELIVERED'
UNION ALL SELECT 'SOU', COUNT_BIG(*) FROM [LS_SOUTH].[LOGISTICS_SOUTH].[dbo].[Shipment] WHERE ExpectedDeliveryAt<SYSUTCDATETIME() AND CurrentStatus<>'DELIVERED';
GO
-- Q3: Event history of a given shipment (replace ID and query the owning site, or union all event fragments).
DECLARE @ShipmentID varchar(20)='SHP-N-0001';
SELECT * FROM [LS_NORTH].[LOGISTICS_NORTH].[dbo].[ShipmentEvent] WHERE ShipmentID=@ShipmentID
UNION ALL SELECT * FROM [LS_CENTRAL].[LOGISTICS_CENTRAL].[dbo].[ShipmentEvent] WHERE ShipmentID=@ShipmentID
UNION ALL SELECT * FROM [LS_SOUTH].[LOGISTICS_SOUTH].[dbo].[ShipmentEvent] WHERE ShipmentID=@ShipmentID
ORDER BY EventAt;
GO
-- Q4: Site workload by shipment status; aggregation runs at each site, only small result sets cross the network.
SELECT 'NOR' SiteID, CurrentStatus, COUNT_BIG(*) ShipmentCount FROM [LS_NORTH].[LOGISTICS_NORTH].[dbo].[Shipment] GROUP BY CurrentStatus
UNION ALL SELECT 'CEN', CurrentStatus, COUNT_BIG(*) FROM [LS_CENTRAL].[LOGISTICS_CENTRAL].[dbo].[Shipment] GROUP BY CurrentStatus
UNION ALL SELECT 'SOU', CurrentStatus, COUNT_BIG(*) FROM [LS_SOUTH].[LOGISTICS_SOUTH].[dbo].[Shipment] GROUP BY CurrentStatus;
GO
