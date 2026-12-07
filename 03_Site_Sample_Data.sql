/* Local demo: run once after 02. Inserts sample operational rows into each regional database and a reporting snapshot at center. */
USE LOGISTICS_NORTH;
GO
INSERT dbo.Shipment(ShipmentID,CustomerID,OriginSiteID,CurrentSiteID,DestinationText,CreatedAt,ExpectedDeliveryAt,CurrentStatus,DeclaredWeightKg) VALUES ('SHP-N-0001',1,'NOR','NOR',N'Đà Nẵng',DATEADD(day,-2,SYSUTCDATETIME()),DATEADD(day,2,SYSUTCDATETIME()),'IN_TRANSIT',12.5),('SHP-N-0002',2,'NOR','NOR',N'Hà Nội',DATEADD(day,-3,SYSUTCDATETIME()),DATEADD(hour,-1,SYSUTCDATETIME()),'DELAYED',3.2);
INSERT dbo.Package(PackageID,ShipmentID,WeightKg,Description) VALUES ('PKG-N-0001','SHP-N-0001',12.5,N'Thiết bị điện tử'),('PKG-N-0002','SHP-N-0002',3.2,N'Tài liệu');
INSERT dbo.Trip(TripID,RouteID,VehicleID,DriverID,DepartAt,PlannedArrivalAt,TripStatus,OwnerSiteID) VALUES ('TRP-N-001',1,1,1,DATEADD(hour,-4,SYSUTCDATETIME()),DATEADD(hour,4,SYSUTCDATETIME()),'IN_TRANSIT','NOR');
INSERT dbo.TripShipment(TripID,ShipmentID,LoadedAt) VALUES ('TRP-N-001','SHP-N-0001',DATEADD(hour,-4,SYSUTCDATETIME()));
INSERT dbo.ShipmentEvent(ShipmentID,SiteID,StatusCode,EventAt,Note) VALUES ('SHP-N-0001','NOR','RECEIVED',DATEADD(day,-2,SYSUTCDATETIME()),N'Kho Bắc tiếp nhận'),('SHP-N-0001','NOR','IN_TRANSIT',DATEADD(hour,-4,SYSUTCDATETIME()),N'Xe rời kho'),('SHP-N-0002','NOR','DELAYED',DATEADD(hour,-1,SYSUTCDATETIME()),N'Chờ bổ sung thông tin giao nhận');
GO
USE LOGISTICS_CENTRAL;
GO
INSERT dbo.Shipment(ShipmentID,CustomerID,OriginSiteID,CurrentSiteID,DestinationText,CreatedAt,ExpectedDeliveryAt,CurrentStatus,DeclaredWeightKg) VALUES ('SHP-C-0001',3,'CEN','CEN',N'TP. Hồ Chí Minh',DATEADD(day,-1,SYSUTCDATETIME()),DATEADD(day,1,SYSUTCDATETIME()),'AT_HUB',25.0);
INSERT dbo.Package(PackageID,ShipmentID,WeightKg,Description) VALUES ('PKG-C-0001','SHP-C-0001',25.0,N'Phụ tùng');
INSERT dbo.Trip(TripID,RouteID,VehicleID,DriverID,DepartAt,PlannedArrivalAt,TripStatus,OwnerSiteID) VALUES ('TRP-C-001',2,2,2,DATEADD(hour,-2,SYSUTCDATETIME()),DATEADD(hour,12,SYSUTCDATETIME()),'IN_TRANSIT','CEN');
INSERT dbo.TripShipment(TripID,ShipmentID,LoadedAt) VALUES ('TRP-C-001','SHP-C-0001',DATEADD(hour,-2,SYSUTCDATETIME()));
INSERT dbo.ShipmentEvent(ShipmentID,SiteID,StatusCode,EventAt,Note) VALUES ('SHP-C-0001','CEN','RECEIVED',DATEADD(day,-1,SYSUTCDATETIME()),N'Kho Trung tiếp nhận'),('SHP-C-0001','CEN','AT_HUB',DATEADD(hour,-2,SYSUTCDATETIME()),N'Đã xếp chuyến đi miền Nam');
GO
USE LOGISTICS_SOUTH;
GO
INSERT dbo.Shipment(ShipmentID,CustomerID,OriginSiteID,CurrentSiteID,DestinationText,CreatedAt,ExpectedDeliveryAt,CurrentStatus,DeclaredWeightKg) VALUES ('SHP-S-0001',1,'SOU','SOU',N'Cần Thơ',DATEADD(day,-4,SYSUTCDATETIME()),DATEADD(day,-1,SYSUTCDATETIME()),'DELIVERED',7.0);
INSERT dbo.Package(PackageID,ShipmentID,WeightKg,Description) VALUES ('PKG-S-0001','SHP-S-0001',7.0,N'Hàng tiêu dùng');
INSERT dbo.Trip(TripID,RouteID,VehicleID,DriverID,DepartAt,PlannedArrivalAt,ActualArrivalAt,TripStatus,OwnerSiteID) VALUES ('TRP-S-001',3,3,3,DATEADD(day,-1,SYSUTCDATETIME()),DATEADD(hour,-2,SYSUTCDATETIME()),DATEADD(hour,-1,SYSUTCDATETIME()),'COMPLETED','SOU');
INSERT dbo.TripShipment(TripID,ShipmentID,LoadedAt,UnloadedAt) VALUES ('TRP-S-001','SHP-S-0001',DATEADD(day,-1,SYSUTCDATETIME()),DATEADD(hour,-1,SYSUTCDATETIME()));
INSERT dbo.ShipmentEvent(ShipmentID,SiteID,StatusCode,EventAt,Note) VALUES ('SHP-S-0001','SOU','RECEIVED',DATEADD(day,-4,SYSUTCDATETIME()),N'Kho Nam tiếp nhận'),('SHP-S-0001','SOU','DELIVERED',DATEADD(hour,-1,SYSUTCDATETIME()),N'Giao hàng thành công');
GO

/* Center keeps a read-only global Shipment snapshot for completeness/reconstruction demos. This seed-time copy is not auto-replicated. */
USE LOGISTICS_CENTER;
GO
INSERT dbo.Shipment(ShipmentID,CustomerID,OriginSiteID,CurrentSiteID,DestinationText,CreatedAt,ExpectedDeliveryAt,CurrentStatus,DeclaredWeightKg)
SELECT ShipmentID,CustomerID,OriginSiteID,CurrentSiteID,DestinationText,CreatedAt,ExpectedDeliveryAt,CurrentStatus,DeclaredWeightKg FROM LOGISTICS_NORTH.dbo.Shipment
UNION ALL SELECT ShipmentID,CustomerID,OriginSiteID,CurrentSiteID,DestinationText,CreatedAt,ExpectedDeliveryAt,CurrentStatus,DeclaredWeightKg FROM LOGISTICS_CENTRAL.dbo.Shipment
UNION ALL SELECT ShipmentID,CustomerID,OriginSiteID,CurrentSiteID,DestinationText,CreatedAt,ExpectedDeliveryAt,CurrentStatus,DeclaredWeightKg FROM LOGISTICS_SOUTH.dbo.Shipment;
GO
