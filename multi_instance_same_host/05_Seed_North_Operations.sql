/* Run on the matching regional instance after 04_Seed_Regional_Reference.sql. */
USE LOGISTICS_NORTH;
GO
INSERT dbo.Shipment(ShipmentID,CustomerID,OriginSiteID,CurrentSiteID,DestinationText,CreatedAt,ExpectedDeliveryAt,CurrentStatus,DeclaredWeightKg) VALUES ('SHP-N-0001',1,'NOR','NOR',N'Đà Nẵng',DATEADD(day,-2,SYSUTCDATETIME()),DATEADD(day,2,SYSUTCDATETIME()),'IN_TRANSIT',12.5),('SHP-N-0002',2,'NOR','NOR',N'Hà Nội',DATEADD(day,-3,SYSUTCDATETIME()),DATEADD(hour,-1,SYSUTCDATETIME()),'DELAYED',3.2);
INSERT dbo.Package(PackageID,ShipmentID,WeightKg,Description) VALUES ('PKG-N-0001','SHP-N-0001',12.5,N'Thiết bị điện tử'),('PKG-N-0002','SHP-N-0002',3.2,N'Tài liệu');
INSERT dbo.Trip(TripID,RouteID,VehicleID,DriverID,DepartAt,PlannedArrivalAt,TripStatus,OwnerSiteID) VALUES ('TRP-N-001',1,1,1,DATEADD(hour,-4,SYSUTCDATETIME()),DATEADD(hour,4,SYSUTCDATETIME()),'IN_TRANSIT','NOR');
INSERT dbo.TripShipment(TripID,ShipmentID,LoadedAt) VALUES ('TRP-N-001','SHP-N-0001',DATEADD(hour,-4,SYSUTCDATETIME()));
INSERT dbo.ShipmentEvent(ShipmentID,SiteID,StatusCode,EventAt,Note) VALUES ('SHP-N-0001','NOR','RECEIVED',DATEADD(day,-2,SYSUTCDATETIME()),N'Kho Bắc tiếp nhận'),('SHP-N-0001','NOR','IN_TRANSIT',DATEADD(hour,-4,SYSUTCDATETIME()),N'Xe rời kho'),('SHP-N-0002','NOR','DELAYED',DATEADD(hour,-1,SYSUTCDATETIME()),N'Chờ bổ sung thông tin giao nhận');
GO
