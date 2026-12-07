/* OPTIONAL: execute on the CENTER instance after replacing server names and credentials.
   Use least-privilege logins; do not use sa or hard-code production passwords. */
-- EXEC master.dbo.sp_addlinkedserver @server=N'LS_NORTH', @srvproduct=N'SQL Server', @provider=N'MSOLEDBSQL', @datasrc=N'<NORTH_HOST_OR_INSTANCE>';
-- EXEC master.dbo.sp_addlinkedsrvlogin @rmtsrvname=N'LS_NORTH', @useself=N'False', @rmtuser=N'<READONLY_LOGIN>', @rmtpassword=N'<PASSWORD_FROM_SECURE_STORE>';
-- Repeat for LS_CENTRAL and LS_SOUTH.
-- EXEC master.dbo.sp_serveroption @server=N'LS_NORTH', @optname=N'data access', @optvalue=N'true';
-- Verify network/firewall rules narrowly allow required SQL traffic; do not disable firewall.
