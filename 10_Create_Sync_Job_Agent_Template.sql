/* OPTIONAL. Run in msdb as a SQL Server Agent administrator after 09 procedure is installed.
   Requires SQL Server Agent service. Not available in SQL Server Express.
   Creates a local job to pull regional shipment rows into the center reporting snapshot every minute.
*/
USE msdb;
GO
IF NOT EXISTS (SELECT 1 FROM msdb.dbo.sysjobs WHERE name=N'Logistics_Refresh_Center_Snapshot')
BEGIN
 EXEC dbo.sp_add_job @job_name=N'Logistics_Refresh_Center_Snapshot', @enabled=1,
  @description=N'Refresh the one-way logistics shipment snapshot at the center.';
 EXEC dbo.sp_add_jobstep @job_name=N'Logistics_Refresh_Center_Snapshot',
  @step_name=N'Refresh snapshot', @subsystem=N'TSQL',
  @database_name=N'LOGISTICS_CENTER',
  @command=N'EXEC dbo.usp_RefreshShipmentSnapshot;';
 EXEC dbo.sp_add_schedule @schedule_name=N'Logistics_Every_One_Minute',
  @enabled=1, @freq_type=4, @freq_interval=1,
  @freq_subday_type=4, @freq_subday_interval=1,
  @active_start_time=000000;
 EXEC dbo.sp_attach_schedule @job_name=N'Logistics_Refresh_Center_Snapshot',
  @schedule_name=N'Logistics_Every_One_Minute';
 EXEC dbo.sp_add_jobserver @job_name=N'Logistics_Refresh_Center_Snapshot';
END;
GO
/* Verify in SSMS: SQL Server Agent > Jobs > Logistics_Refresh_Center_Snapshot.
   Stop/disable the job from SSMS after the demo if you do not want it to keep running.
*/
