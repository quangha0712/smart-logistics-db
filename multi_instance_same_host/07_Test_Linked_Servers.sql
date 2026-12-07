/* Run on CENTER after configuring remote login mappings in SSMS. All three queries should return rows. */
SELECT TOP (5) * FROM [LS_NORTH].[LOGISTICS_NORTH].[dbo].[Shipment];
SELECT TOP (5) * FROM [LS_CENTRAL].[LOGISTICS_CENTRAL].[dbo].[Shipment];
SELECT TOP (5) * FROM [LS_SOUTH].[LOGISTICS_SOUTH].[dbo].[Shipment];
GO
