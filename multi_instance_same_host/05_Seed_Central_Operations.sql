/* Run on the matching regional instance after 04_Seed_Regional_Reference.sql. */
USE LOGISTICS_CENTRAL;
GO
INSERT dbo.Shipment(ShipmentID,CustomerID,OriginSiteID,CurrentSiteID,DestinationText,CreatedAt,ExpectedDeliveryAt,CurrentStatus,DeclaredWeightKg) VALUES ('SHP-C-0001',3,'CEN','CEN',N'TP. Hồ Chí Minh',DATEADD(day,-1,SYSUTCDATETIME()),DATEADD(day,1,SYSUTCDATETIME()),'AT_HUB',25.0);
INSERT dbo.Package(PackageID,ShipmentID,WeightKg,Description) VALUES ('PKG-C-0001','SHP-C-0001',25.0,N'Phụ tùng');
INSERT dbo.Trip(TripID,RouteID,VehicleID,DriverID,DepartAt,PlannedArrivalAt,TripStatus,OwnerSiteID) VALUES ('TRP-C-001',2,2,2,DATEADD(hour,-2,SYSUTCDATETIME()),DATEADD(hour,12,SYSUTCDATETIME()),'IN_TRANSIT','CEN');
INSERT dbo.TripShipment(TripID,ShipmentID,LoadedAt) VALUES ('TRP-C-001','SHP-C-0001',DATEADD(hour,-2,SYSUTCDATETIME()));
INSERT dbo.ShipmentEvent(ShipmentID,SiteID,StatusCode,EventAt,Note) VALUES ('SHP-C-0001','CEN','RECEIVED',DATEADD(day,-1,SYSUTCDATETIME()),N'Kho Trung tiếp nhận'),('SHP-C-0001','CEN','AT_HUB',DATEADD(hour,-2,SYSUTCDATETIME()),N'Đã xếp chuyến đi miền Nam');
GO
