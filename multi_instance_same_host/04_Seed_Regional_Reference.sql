/* Run on each regional instance after creating local database/schema and after configuring its catalog values.
   Keep identity values and reference rows aligned with the center for this demonstration. */
USE LOGISTICS_NORTH; -- change to LOGISTICS_CENTRAL or LOGISTICS_SOUTH on that instance
GO
INSERT dbo.Site(SiteID,SiteName,Region,SiteType) VALUES ('CTR',N'Trung tâm điều phối',N'Toàn quốc','CENTER'),('NOR',N'Kho miền Bắc',N'Miền Bắc','WAREHOUSE'),('CEN',N'Kho miền Trung',N'Miền Trung','WAREHOUSE'),('SOU',N'Kho miền Nam',N'Miền Nam','WAREHOUSE');
INSERT dbo.StatusType(StatusCode,StatusName,IsTerminal) VALUES ('CREATED',N'Mới tạo',0),('RECEIVED',N'Kho đã tiếp nhận',0),('IN_TRANSIT',N'Đang vận chuyển',0),('AT_HUB',N'Đến điểm trung chuyển',0),('OUT_FOR_DELIVERY',N'Đang giao',0),('DELIVERED',N'Đã giao',1),('DELAYED',N'Chậm tiến độ',0),('EXCEPTION',N'Phát sinh sự cố',0),('CANCELLED',N'Đã hủy',1);
INSERT dbo.Route(OriginSiteID,DestinationSiteID,DistanceKm,EstimatedHours) VALUES ('NOR','CEN',500,8),('CEN','SOU',850,14),('NOR','SOU',1350,24),('CTR','NOR',10,1),('CTR','CEN',10,1),('CTR','SOU',10,1);
SET IDENTITY_INSERT dbo.Customer ON;
INSERT dbo.Customer(CustomerID,FullName,CreatedAt) VALUES (1,N'Nguyễn An',SYSUTCDATETIME()),(2,N'Trần Bình',SYSUTCDATETIME()),(3,N'Lê Chi',SYSUTCDATETIME());
SET IDENTITY_INSERT dbo.Customer OFF;
INSERT dbo.CustomerContact(CustomerID,Phone) VALUES (1,'0900000001'),(2,'0900000002'),(3,'0900000003');
INSERT dbo.Driver(FullName,Phone,HomeSiteID) VALUES (N'Phạm Minh','0911000001','NOR'),(N'Võ Lan','0911000002','CEN'),(N'Đặng Hải','0911000003','SOU');
INSERT dbo.Vehicle(PlateNumber,VehicleType,CapacityKg,HomeSiteID) VALUES ('29A-10001',N'Xe tải 5 tấn',5000,'NOR'),('43A-20002',N'Xe tải 8 tấn',8000,'CEN'),('51A-30003',N'Xe tải 10 tấn',10000,'SOU');
GO
