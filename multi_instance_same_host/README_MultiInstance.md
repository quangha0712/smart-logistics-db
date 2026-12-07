# Multi-instance demo on one physical computer

This profile runs four independent SQL Server instances on one Windows PC: one Center instance and three warehouse instances. Each SQL Server service owns its site's database. Center queries the three warehouse instances through Linked Server over separate TCP ports on localhost. This demonstrates multi-instance distribution in a lab; it does not model geographic distance or independent physical failure domains. The `_Local` scripts remain the fallback for one instance/four databases.

> The project contains the Linked Server creation and test scripts, but this profile has not been executed on the team's PC. Install/start the required instances and configure actual ports/logins before claiming successful remote connectivity. SQL Server Linked Server is a remote query connection; shipment synchronization is handled separately by `usp_RefreshShipmentSnapshot`.

## A. Prepare instances

Use the existing `SQLEXPRESS` instance as Center if desired, then install three additional named Database Engine instances for North, Central and South. This machine currently reports `SQLEXPRESS` as its running instance; the other three instances still need to be installed/started. Example names: `LOGNOR`, `LOGCEN`, `LOGSOU`. In SSMS connect using `localhost\SQLEXPRESS`, `localhost\LOGNOR`, etc. Alternatively connect by the configured TCP endpoints such as `localhost,14331`.

Configure a unique fixed TCP port per instance in SQL Server Configuration Manager:

1. SQL Server Network Configuration > Protocols for `<instance>` > enable TCP/IP.
2. TCP/IP Properties > IP Addresses > IPAll: clear TCP Dynamic Ports; set a unique TCP Port. Suggested ports: Center 14331, North 14332, Central 14333, South 14334 (change if already used).
3. Restart each SQL Server service. Confirm each instance accepts SSMS connection at `localhost,<port>`.
4. Enable Mixed Mode only if using SQL logins for remote mappings. After creating the site databases, run `06b_Create_ReadOnly_Login_Template.sql` separately on each regional instance; change its `USE` database and replace the password placeholder locally. Do not map `sa` or save a real password in the shared folder.

For loopback links on the same computer, avoid broad inbound firewall exposure. If Windows Firewall blocks the local TCP route, allow only the required SQL ports and local/private profile; do not disable the firewall.

## B. Install each site's database

Run the matching create and schema scripts while connected to each instance:

| Instance | Database creation | Schema |
|---|---|---|
| LOGCTR | `01_Create_Center_Database.sql` | `02_Create_Center_Schema.sql` |
| LOGNOR | `01_Create_North_Database.sql` | `02_Create_North_Schema.sql` |
| LOGCEN | `01_Create_Central_Database.sql` | `02_Create_Central_Schema.sql` |
| LOGSOU | `01_Create_South_Database.sql` | `02_Create_South_Schema.sql` |

Then seed reference data:

1. On Center, run `03_Seed_Center_Reference.sql`.
2. On each regional instance, run `04_Seed_Regional_Reference.sql` after changing its `USE LOGISTICS_NORTH` line to the local DB name, then run the matching `05_Seed_<site>_Operations.sql`.
3. Regional reference values deliberately match for the sample (site/status/route/customer IDs). This is initial seed data, not automatic reference-data replication.

## C. Connect Center to regional instances

`06_Create_Linked_Servers.sql` expects static ports 14332/14333/14334. Edit `@datasrc` if you chose other ports. Run it on Center as sysadmin. In SSMS, for each alias `LS_NORTH`, `LS_CENTRAL`, `LS_SOUTH`, open Properties > Security and map the dedicated `ls_reader` login created on that remote instance. Enter its password in the UI; never save it in project files.

Run `07_Test_Linked_Servers.sql` on Center. Each SELECT must return the sample rows before continuing. If the OLE DB provider is unavailable, install Microsoft's OLE DB Driver for SQL Server (MSOLEDBSQL) on the Center machine and restart SSMS.

## D. Install remote query, sync and checks

On Center:

1. Run `..\05_Distributed_Queries.sql` for four-part Linked Server queries.
2. Run `..\09_Center_Snapshot_Sync.sql` to create `LOGISTICS_CENTER.dbo.usp_RefreshShipmentSnapshot`.
3. Run `EXEC LOGISTICS_CENTER.dbo.usp_RefreshShipmentSnapshot;` to pull shipments into the reporting snapshot.
4. Run `08_Fragmentation_Checks_MultiInstance.sql`. Expected initial checks: no missing IDs, no extra IDs, no duplicate shipment keys, and zero rows outside each site predicate.
5. For live workflow demo, run `09_Programmability_North.sql` (and optionally Central/South) on its respective warehouse instance. Create/update an example shipment at the site, then refresh Center snapshot and query it centrally.
6. Optional scheduled refresh: use `..\10_Create_Sync_Job_Agent_Template.sql` on Center if SQL Server Agent is available. SQL Server Express does not include Agent; run the procedure manually.

## E. Demo flow

1. Show four SSMS connections and explain that all instances run on one physical PC but have separate databases, services and TCP endpoints.
2. Run the three tests from `07_Test_Linked_Servers.sql` to prove each remote site is reachable.
3. Run the distributed queries in `05_Distributed_Queries.sql`; explain filtering/aggregation at each site and result union at Center.
4. On North, call `dbo.usp_CreateShipment`, then `dbo.usp_RecordShipmentEvent`. Query `Shipment` and `ShipmentEvent` locally.
5. On Center, run `usp_RefreshShipmentSnapshot`; query the new shipment in the Center snapshot.
6. Run `08_Fragmentation_Checks_MultiInstance.sql`; capture correctness output.
7. Capture actual execution plan and `SET STATISTICS IO, TIME ON` for report evidence. The small sample dataset demonstrates query flow, not production performance.

## Troubleshooting

- Login timeout: confirm instance service is running, TCP/IP enabled, fixed port correct, and SQL login allowed on that instance.
- Error 7303/provider not registered: install MSOLEDBSQL on Center; check the provider listed under Server Objects > Linked Servers > Providers.
- Login failed remotely: recheck Linked Server Security mapping and remote login database permissions.
- Invalid object/table: run matching create DB/schema/seed scripts on each instance in the order above.
- Linked Server alias not found: create all three aliases in `06_Create_Linked_Servers.sql` and refresh Object Explorer.
