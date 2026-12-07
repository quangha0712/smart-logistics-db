/* Run on the CENTER instance as sysadmin after enabling TCP/IP and fixed ports on each instance.
   Replace ports with the actual TCP ports configured on this host. SQL logins/security mappings
   are configured separately in SSMS Security tab; do not store passwords in this script.
*/
USE master;
GO
IF NOT EXISTS (SELECT 1 FROM sys.servers WHERE name=N'LS_NORTH')
 EXEC master.dbo.sp_addlinkedserver @server=N'LS_NORTH', @srvproduct=N'', @provider=N'MSOLEDBSQL', @datasrc=N'localhost,14332';
IF NOT EXISTS (SELECT 1 FROM sys.servers WHERE name=N'LS_CENTRAL')
 EXEC master.dbo.sp_addlinkedserver @server=N'LS_CENTRAL', @srvproduct=N'', @provider=N'MSOLEDBSQL', @datasrc=N'localhost,14333';
IF NOT EXISTS (SELECT 1 FROM sys.servers WHERE name=N'LS_SOUTH')
 EXEC master.dbo.sp_addlinkedserver @server=N'LS_SOUTH', @srvproduct=N'', @provider=N'MSOLEDBSQL', @datasrc=N'localhost,14334';
EXEC master.dbo.sp_serveroption @server=N'LS_NORTH', @optname=N'data access', @optvalue=N'true';
EXEC master.dbo.sp_serveroption @server=N'LS_CENTRAL', @optname=N'data access', @optvalue=N'true';
EXEC master.dbo.sp_serveroption @server=N'LS_SOUTH', @optname=N'data access', @optvalue=N'true';
GO
/* Then in SSMS, for each linked server: Server Objects > Linked Servers > right-click alias > Properties > Security.
   Choose 'Be made using this security context'; enter the read-only SQL login created on the remote instance.
   Grant that remote login db_datareader on the corresponding LOGISTICS_* database.
*/
