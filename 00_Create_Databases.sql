/* Local demo: run once on one SQL Server instance to create all four logical site databases. For multi-instance deployment, edit to create only the database hosted on each instance. */
IF DB_ID(N'LOGISTICS_CENTER') IS NULL CREATE DATABASE LOGISTICS_CENTER;
IF DB_ID(N'LOGISTICS_NORTH') IS NULL CREATE DATABASE LOGISTICS_NORTH;
IF DB_ID(N'LOGISTICS_CENTRAL') IS NULL CREATE DATABASE LOGISTICS_CENTRAL;
IF DB_ID(N'LOGISTICS_SOUTH') IS NULL CREATE DATABASE LOGISTICS_SOUTH;
GO
