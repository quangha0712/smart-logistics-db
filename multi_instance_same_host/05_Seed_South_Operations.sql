/* Run on the matching regional instance after 04_Seed_Regional_Reference.sql. */
USE LOGISTICS_SOUTH;
GO
INSERT dbo.Shipment(ShipmentID,CustomerID,OriginSiteID,CurrentSiteID,DestinationText,CreatedAt,ExpectedDeliveryAt,CurrentStatus,DeclaredWeightKg) VALUES ('SHP-S-0001',1,'SOU','SOU',N'Cần Thơ',DATEADD(day,-4,SYSUTCDATETIME()),DATEADD(day,-1,SYSUTCDATETIME()),'DELIVERED',7.0);
INSERT dbo.Package(PackageID,ShipmentID,WeightKg,Description) VALUES ('PKG-S-0001','SHP-S-0001',7.0,N'Hàng tiêu dùng');
INSERT dbo.Trip(TripID,RouteID,VehicleID,DriverID,DepartAt,PlannedArrivalAt,ActualArrivalAt,TripStatus,OwnerSiteID) VALUES ('TRP-S-001',3,3,3,DATEADD(day,-1,SYSUTCDATETIME()),DATEADD(hour,-2,SYSUTCDATETIME()),DATEADD(hour,-1,SYSUTCDATETIME()),'COMPLETED','SOU');
INSERT dbo.TripShipment(TripID,ShipmentID,LoadedAt,UnloadedAt) VALUES ('TRP-S-001','SHP-S-0001',DATEADD(day,-1,SYSUTCDATETIME()),DATEADD(hour,-1,SYSUTCDATETIME()));
INSERT dbo.ShipmentEvent(ShipmentID,SiteID,StatusCode,EventAt,Note) VALUES ('SHP-S-0001','SOU','RECEIVED',DATEADD(day,-4,SYSUTCDATETIME()),N'Kho Nam tiếp nhận'),('SHP-S-0001','SOU','DELIVERED',DATEADD(hour,-1,SYSUTCDATETIME()),N'Giao hàng thành công');
GO
