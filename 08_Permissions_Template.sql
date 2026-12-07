/* Apply in each site DB; create logins separately per instance. Replace role names and map users. */
USE LOGISTICS_NORTH;
GO
IF DATABASE_PRINCIPAL_ID(N'logistics_operator') IS NULL CREATE ROLE logistics_operator;
GRANT SELECT ON dbo.Site TO logistics_operator;
GRANT SELECT ON dbo.StatusType TO logistics_operator;
GRANT SELECT,INSERT,UPDATE ON dbo.Shipment TO logistics_operator;
GRANT SELECT,INSERT ON dbo.ShipmentEvent TO logistics_operator;
GRANT SELECT,INSERT,UPDATE ON dbo.Package TO logistics_operator;
GRANT SELECT ON dbo.Trip TO logistics_operator;
-- Do not grant DELETE or db_owner to operational users by default.
