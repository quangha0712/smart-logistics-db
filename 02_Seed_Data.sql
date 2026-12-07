/* Local demo: run once after 01. Seeds shared lookup rows at the center and copies them to all three regional databases on this same instance. */
USE LOGISTICS_CENTER;
GO
INSERT dbo.Site(SiteID,SiteName,Region,SiteType) VALUES ('CTR',N'Trung tâm điều phối',N'Toàn quốc','CENTER'),('NOR',N'Kho miền Bắc',N'Miền Bắc','WAREHOUSE'),('CEN',N'Kho miền Trung',N'Miền Trung','WAREHOUSE'),('SOU',N'Kho miền Nam',N'Miền Nam','WAREHOUSE');
INSERT dbo.StatusType(StatusCode,StatusName,IsTerminal) VALUES ('CREATED',N'Mới tạo',0),('RECEIVED',N'Kho đã tiếp nhận',0),('IN_TRANSIT',N'Đang vận chuyển',0),('AT_HUB',N'Đến điểm trung chuyển',0),('OUT_FOR_DELIVERY',N'Đang giao',0),('DELIVERED',N'Đã giao',1),('DELAYED',N'Chậm tiến độ',0),('EXCEPTION',N'Phát sinh sự cố',0),('CANCELLED',N'Đã hủy',1);
INSERT dbo.Route(OriginSiteID,DestinationSiteID,DistanceKm,EstimatedHours) VALUES ('NOR','CEN',500,8),('CEN','SOU',850,14),('NOR','SOU',1350,24),('CTR','NOR',10,1),('CTR','CEN',10,1),('CTR','SOU',10,1);
INSERT dbo.Customer(FullName) VALUES (N'Nguyễn An'),(N'Trần Bình'),(N'Lê Chi');
INSERT dbo.CustomerContact(CustomerID,Phone) VALUES (1,'0900000001'),(2,'0900000002'),(3,'0900000003');
INSERT dbo.Driver(FullName,Phone,HomeSiteID) VALUES (N'Phạm Minh','0911000001','NOR'),(N'Võ Lan','0911000002','CEN'),(N'Đặng Hải','0911000003','SOU');
INSERT dbo.Vehicle(PlateNumber,VehicleType,CapacityKg,HomeSiteID) VALUES ('29A-10001',N'Xe tải 5 tấn',5000,'NOR'),('43A-20002',N'Xe tải 8 tấn',8000,'CEN'),('51A-30003',N'Xe tải 10 tấn',10000,'SOU');
GO
/* Copy shared reference rows into every regional database. Demo data is deliberately site-owned. */
DECLARE @db sysname, @sql nvarchar(max);
DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT name FROM sys.databases WHERE name IN ('LOGISTICS_NORTH','LOGISTICS_CENTRAL','LOGISTICS_SOUTH');
OPEN c; FETCH NEXT FROM c INTO @db;
WHILE @@FETCH_STATUS=0 BEGIN
 SET @sql=N'USE '+QUOTENAME(@db)+N'; INSERT dbo.Site(SiteID,SiteName,Region,SiteType) SELECT SiteID,SiteName,Region,SiteType FROM LOGISTICS_CENTER.dbo.Site; INSERT dbo.StatusType SELECT * FROM LOGISTICS_CENTER.dbo.StatusType; INSERT dbo.Route(OriginSiteID,DestinationSiteID,DistanceKm,EstimatedHours,IsActive) SELECT OriginSiteID,DestinationSiteID,DistanceKm,EstimatedHours,IsActive FROM LOGISTICS_CENTER.dbo.Route; SET IDENTITY_INSERT dbo.Customer ON; INSERT dbo.Customer(CustomerID,FullName,CreatedAt) SELECT CustomerID,FullName,CreatedAt FROM LOGISTICS_CENTER.dbo.Customer; SET IDENTITY_INSERT dbo.Customer OFF; INSERT dbo.CustomerContact(CustomerID,Phone) SELECT CustomerID,Phone FROM LOGISTICS_CENTER.dbo.CustomerContact; INSERT dbo.Driver(FullName,Phone,HomeSiteID,IsActive) SELECT FullName,Phone,HomeSiteID,IsActive FROM LOGISTICS_CENTER.dbo.Driver; INSERT dbo.Vehicle(PlateNumber,VehicleType,CapacityKg,HomeSiteID,IsActive) SELECT PlateNumber,VehicleType,CapacityKg,HomeSiteID,IsActive FROM LOGISTICS_CENTER.dbo.Vehicle;';
 EXEC sys.sp_executesql @sql;
 FETCH NEXT FROM c INTO @db;
END
CLOSE c; DEALLOCATE c;
GO
