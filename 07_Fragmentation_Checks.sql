/* Preconditions: linked servers configured; demo global reconstruction is UNION ALL of 3 disjoint horizontal fragments. */
-- Completeness + reconstruction: count all regional rows and compare with reconstructed union.
WITH Reconstructed AS (
 SELECT ShipmentID FROM [LS_NORTH].[LOGISTICS_NORTH].[dbo].[Shipment]
 UNION ALL SELECT ShipmentID FROM [LS_CENTRAL].[LOGISTICS_CENTRAL].[dbo].[Shipment]
 UNION ALL SELECT ShipmentID FROM [LS_SOUTH].[LOGISTICS_SOUTH].[dbo].[Shipment]
)
SELECT (SELECT COUNT_BIG(*) FROM Reconstructed) AS ReconstructedRows,
       (SELECT COUNT_BIG(*) FROM LOGISTICS_CENTER.dbo.Shipment) AS GlobalSnapshotRows,
       (SELECT COUNT_BIG(DISTINCT ShipmentID) FROM Reconstructed) AS DistinctShipmentIDs,
       (SELECT COUNT_BIG(*) FROM LOGISTICS_CENTER.dbo.Shipment g WHERE NOT EXISTS (SELECT 1 FROM Reconstructed r WHERE r.ShipmentID=g.ShipmentID)) AS MissingFromFragments,
       (SELECT COUNT_BIG(*) FROM Reconstructed r WHERE NOT EXISTS (SELECT 1 FROM LOGISTICS_CENTER.dbo.Shipment g WHERE g.ShipmentID=r.ShipmentID)) AS NotInGlobalSnapshot,
       CASE WHEN (SELECT COUNT_BIG(*) FROM Reconstructed)=(SELECT COUNT_BIG(DISTINCT ShipmentID) FROM Reconstructed) THEN 'PASS: disjoint' ELSE 'FAIL: overlap' END AS DisjointnessCheck;
GO
-- Per-fragment predicate verification (replace site ID if site partitioning changes).
SELECT 'NORTH' FragmentName, COUNT_BIG(*) RowsOutsidePredicate FROM [LS_NORTH].[LOGISTICS_NORTH].[dbo].[Shipment] WHERE CurrentSiteID<>'NOR'
UNION ALL SELECT 'CENTRAL',COUNT_BIG(*) FROM [LS_CENTRAL].[LOGISTICS_CENTRAL].[dbo].[Shipment] WHERE CurrentSiteID<>'CEN'
UNION ALL SELECT 'SOUTH',COUNT_BIG(*) FROM [LS_SOUTH].[LOGISTICS_SOUTH].[dbo].[Shipment] WHERE CurrentSiteID<>'SOU';
GO
-- Duplicate key check across fragments.
WITH U AS (SELECT ShipmentID FROM [LS_NORTH].[LOGISTICS_NORTH].[dbo].[Shipment] UNION ALL SELECT ShipmentID FROM [LS_CENTRAL].[LOGISTICS_CENTRAL].[dbo].[Shipment] UNION ALL SELECT ShipmentID FROM [LS_SOUTH].[LOGISTICS_SOUTH].[dbo].[Shipment])
SELECT ShipmentID,COUNT(*) Copies FROM U GROUP BY ShipmentID HAVING COUNT(*)>1;
GO

-- Vertical fragmentation reconstruction: identity/name facts joined to protected contact fragment. Run in any site DB.
USE LOGISTICS_NORTH;
GO
SELECT c.CustomerID,c.FullName,cc.Phone,c.CreatedAt FROM dbo.Customer c JOIN dbo.CustomerContact cc ON cc.CustomerID=c.CustomerID;
GO
