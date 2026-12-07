/* Run separately on each regional SQL Server instance as sysadmin.
   Change database name and replace the placeholder password before execution.
   Do not commit a real password to Git or leave it in the shared project copy.
*/
USE master;
GO
IF NOT EXISTS (SELECT 1 FROM sys.sql_logins WHERE name=N'ls_reader')
 CREATE LOGIN [ls_reader] WITH PASSWORD=N'<REPLACE_WITH_A_STRONG_LOCAL_DEMO_PASSWORD>', CHECK_POLICY=ON;
GO
USE LOGISTICS_NORTH; -- change to LOGISTICS_CENTRAL or LOGISTICS_SOUTH on that instance
GO
IF DATABASE_PRINCIPAL_ID(N'ls_reader') IS NULL CREATE USER [ls_reader] FOR LOGIN [ls_reader];
ALTER ROLE db_datareader ADD MEMBER [ls_reader];
GO
