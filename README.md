# SQL Server project — Hệ thống Logistics Thông minh

## 1. Mục tiêu

Project mô phỏng CSDL phân tán cho nghiệp vụ vận chuyển hàng qua mạng lưới kho. Đây là project nguồn để nhóm khai thác khi viết báo cáo, slide, biên bản/tiến độ và phần minh chứng cho bài kiểm tra giữa kỳ. Mô hình tham khảo bố cục BTL CSDLPT Quản lý Cửa hàng Thực phẩm Nhóm 06: phân tích nghiệp vụ, ERD/lược đồ, phân mảnh, định vị, đồng bộ/nhân bản, cài đặt SQL Server, truy vấn và thủ tục.

Portbase chỉ là ví dụ về chia sẻ dữ liệu logistics giữa nhiều bên; project này không cài hay sao chép Portbase.

## 2. Giả định phạm vi

- Bốn site logic: trung tâm `CTR`, kho Bắc `NOR`, kho Trung `CEN`, kho Nam `SOU`.
- Ba kho vùng là nơi ghi chính vận đơn đang thuộc trách nhiệm của kho. Trung tâm điều phối đọc và tổng hợp dữ liệu; danh mục dùng chung được phân phối tới kho.
- Một vận đơn chỉ thuộc một mảnh ngang tại một thời điểm. Trong profile `_Local`, procedure bàn giao tạo yêu cầu tại trung tâm; kho nhận xác nhận thì một transaction trên cùng SQL Server chuyển `Shipment`, `Package` và lịch sử `ShipmentEvent` sang database kho nhận, ghi sự kiện tiếp nhận và cập nhật audit. Demo hiện yêu cầu vận đơn không còn liên kết trong `TripShipment`; liên kết/chuyến không được chuyển theo. Yêu cầu đang chờ có thể hủy để trả trạng thái về kho gửi. Profile nhiều instance chưa hỗ trợ chuyển quyền atomic; cần dùng quy trình staged/outbox và đối soát khi mở rộng.
- “Thông minh” ở phạm vi đồ án là cảnh báo quy tắc (quá hạn, chậm cập nhật, tồn tại kho lâu), không tuyên bố có AI tối ưu tuyến.
- Script dùng UTC cho mốc thời gian để thống nhất dữ liệu giữa site.
- Site và số lượng database có thể thay đổi theo yêu cầu thực tế của giảng viên.

## 3. Kiến trúc triển khai

```text
                         +-----------------------+
                         | LOGISTICS_CENTER      |
                         | danh mục + điều phối  |
                         +-----------+-----------+
                                     | Linked Server / truy vấn liên site
                  +------------------+------------------+
                  |                  |                  |
           +------v------+    +------v------+    +------v------+
           | NORTH       |    | CENTRAL     |    | SOUTH       |
           | shipments   |    | shipments   |    | shipments   |
           | events      |    | events      |    | events      |
           +-------------+    +-------------+    +-------------+
```

Project có hai profile. **Một instance/bốn database** dùng file `_Local` để chạy nhanh. **Nhiều instance trên cùng một máy vật lý** dùng bộ cài tại [`multi_instance_same_host/README_MultiInstance.md`](multi_instance_same_host/README_MultiInstance.md): mỗi SQL Server instance đại diện một site, trung tâm kết nối ba kho qua TCP loopback và Linked Server. Cách này thể hiện phân tán giữa các instance nhưng không tương đương triển khai ở các địa điểm/máy vật lý độc lập. Cần cấu hình TCP port và login theo hướng dẫn.

Linked Server là cơ chế truy vấn từ SQL Server này sang SQL Server khác; nó không tự bảo đảm replication, đồng bộ hai chiều, phân quyền theo nghiệp vụ hay xử lý xung đột.

### Có cần Linked Server không?

- **Để chạy nhanh trên một máy:** không cần. Dùng các file `_Local`; bốn database trong cùng instance cho phép minh họa truy vấn liên database, nhưng không chứng minh các site chạy trên các máy chủ vật lý riêng.
- **Để demo truy vấn phân tán giữa các SQL Server instance:** dùng profile `multi_instance_same_host`. Project đã có script tạo database/schema theo site, tạo alias `LS_NORTH`/`LS_CENTRAL`/`LS_SOUTH` và test kết nối. Nhóm có thể đặt bốn instance trên cùng PC với port riêng.
- **Trạng thái và giới hạn:** project đã có scripts dùng Linked Server, nhưng chưa cấu hình/xác nhận kết nối trên máy nhóm. Linked Server chỉ mở kết nối/truy vấn từ xa; nó không tự sao chép bảng. Project đồng bộ snapshot vận đơn một chiều qua thủ tục `usp_RefreshShipmentSnapshot`, có thể chạy định kỳ bằng `10_Create_Sync_Job_Agent_Template.sql`. Đây là đồng bộ pull đơn giản, không phải SQL Server transactional replication Publisher/Subscriber và không có transaction atomic giữa sites. Nếu giảng viên yêu cầu đúng tính năng Replication như bài mẫu, cần cấu hình thêm Publisher/Distributor/Subscriber riêng và trình bày ảnh trạng thái replication.

## 4. Lược đồ dữ liệu

| Bảng | Vai trò |
|---|---|
| Site | Danh mục điểm logistics và vùng |
| Customer | Định danh và tên khách hàng (mảnh dọc thông tin cơ bản) |
| CustomerContact | Điện thoại liên hệ (mảnh dọc hạn chế truy cập; nối lại bằng CustomerID) |
| StatusType | Danh mục trạng thái vận đơn dùng chung |
| Shipment | Vận đơn, site gốc/site đang chịu trách nhiệm, hạn giao, trạng thái |
| Package | Kiện hàng thuộc vận đơn |
| ShipmentEvent | Nhật ký trạng thái, site phát sinh, thời gian, ghi chú và dữ liệu cảm biến tùy chọn |
| Route | Tuyến giữa các site, khoảng cách và thời gian dự kiến |
| Driver, Vehicle | Tài xế và phương tiện |
| Trip | Chuyến vận tải, tuyến, xe, tài xế và thời gian |
| TripShipment | Quan hệ nhiều-nhiều giữa chuyến và vận đơn |

Khóa chính là mã vận đơn/kiện/chuyến hoặc khóa số identity cho thực thể nội bộ. Khóa ngoại kiểm tra tham chiếu; CHECK giới hạn giá trị hợp lệ; index hỗ trợ tra cứu trạng thái, sự kiện theo vận đơn và chuyến theo site.

## 5. Kế hoạch phân mảnh, định vị, nhân bản

- **Phân mảnh ngang nguyên thủy:** `Shipment_NOR = σ(CurrentSiteID='NOR')(Shipment)`; tương tự `CEN`, `SOU`. Khi vận đơn đổi site, về lý thuyết nó rời mảnh cũ và vào mảnh mới trong một quy trình giao nhận có kiểm soát.
- **Phân mảnh ngang dẫn xuất:** `Package`, `ShipmentEvent`, `TripShipment` được đặt cùng site với vận đơn/chuyến liên quan để truy cập vận hành cục bộ; lưu ý một lịch sử đi qua nhiều site có thể cần phân mảnh theo site phát sinh sự kiện, không nhất thiết chỉ theo site hiện tại.
- **Danh mục nhân bản:** `Site`, `StatusType`, tuyến và một số danh mục ít thay đổi được copy từ trung tâm xuống kho khi khởi tạo.
- **Đồng bộ báo cáo:** `09_Center_Snapshot_Sync.sql` kéo vận đơn từ ba site lên snapshot tại trung tâm. Có thể gọi thủ công hoặc lên lịch bằng SQL Server Agent. Kho vẫn là nơi ghi chính; đồng bộ một chiều này có độ trễ, không phải replication hai chiều và không bảo đảm transaction atomic giữa các server.
- **Định vị:** bảng vận hành của từng kho ở database vùng; danh mục gốc ở `LOGISTICS_CENTER`; trung tâm giữ một snapshot mẫu của `Shipment` để so sánh tính đầy đủ/tái thiết. Truy vấn vận hành toàn mạng tại trung tâm thông qua Linked Server.
- **Phân mảnh dọc:** `Customer(CustomerID, FullName, CreatedAt)` và `CustomerContact(CustomerID, Phone)` tách thuộc tính liên hệ khỏi thông tin cơ bản. `CustomerID` lặp ở hai mảnh theo ngoại lệ khóa, và phép join trên khóa tái thiết quan hệ khách hàng đầy đủ. Mẫu này minh họa phân mảnh dọc; cần phân quyền phù hợp vì các database demo vẫn có bản sao cùng cấu trúc.

### Tính đúng đắn

- **Đầy đủ:** các mảnh phải bao phủ mọi vận đơn hợp lệ; predicate site phân hoạch cần bao gồm toàn bộ site/giá trị. Script 07 đối chiếu ID của hợp `UNION ALL` với `LOGISTICS_CENTER.dbo.Shipment` snapshot, báo số dòng thiếu/thừa.
- **Tái thiết:** phép `UNION ALL` ba mảnh tạo quan hệ vận đơn toàn cục; bảng con nối qua `ShipmentID`.
- **Tách biệt:** một vận đơn không được đồng thời thuộc hai mảnh ghi chính. Script `07_Fragmentation_Checks.sql` kiểm tra predicate và trùng khóa mẫu.
- **Lặp khóa:** trong phân mảnh dọc, khóa chính được lặp ở các mảnh dọc để tái thiết bằng join; đó là ngoại lệ có chủ đích, không phải vi phạm tách biệt thuộc tính.

## 6. Cài đặt theo thứ tự

Yêu cầu: SQL Server 2019+ (khuyến nghị SQL Server 2022) và SSMS. Dùng tài khoản có quyền tạo database để cài; sau đó dùng user ứng dụng quyền tối thiểu.

1. Chạy `00_Create_Databases.sql` trên một instance SQL Server.
2. Chạy `01_Create_Schema.sql` trên cùng instance (tạo schema tương tự trong cả bốn database).
3. Chạy `02_Seed_Data.sql` một lần để tạo danh mục chung tại trung tâm và sao chép danh mục mẫu sang ba database kho.
4. Chạy `03_Site_Sample_Data.sql` để nạp vận đơn/chuyến/sự kiện minh họa.
5. **Nếu chọn profile multi-instance:** dừng chuỗi cài local tại đây và làm theo `multi_instance_same_host/README_MultiInstance.md`; không chạy chung các script seed local. Nếu chọn local demo, bỏ qua Linked Server và tiếp tục các bước `_Local` bên dưới.
6. Chạy `11_Shipment_Handover_Local.sql` để tạo bảng audit bàn giao và các procedure yêu cầu/tiếp nhận/hủy. Script này chỉ dành cho profile `_Local` trên một instance.
7. Chạy `06_Local_Programmability.sql` để cài view, trigger và stored procedure trong `LOGISTICS_NORTH`. Muốn có thủ tục tại kho khác, đổi dòng `USE LOGISTICS_NORTH` trong script sang database tương ứng rồi chạy lại.
8. Chạy `05_Distributed_Queries_Local.sql` trên cùng instance để demo truy vấn qua ba database kho.
9. Chạy `09_Center_Snapshot_Sync_Local.sql` để tạo thủ tục đồng bộ; thực thi `EXEC LOGISTICS_CENTER.dbo.usp_RefreshShipmentSnapshot;`.
10. Chạy `12_Java_Scheduled_Jobs_Local.sql` để tạo hàng đợi job, cấu hình lịch và thủ tục quét cảnh báo quá hạn.
11. Chạy `13_External_Interface_Demo_Local.sql` để tạo inbox tích hợp và nạp payload JSON mô phỏng từ đối tác.
12. Chạy `07_Fragmentation_Checks_Local.sql` để đối chiếu các mảnh và tái thiết dọc.
13. Tùy chọn, chỉnh `08_Permissions_Template.sql`, tạo login/user theo môi trường rồi cấp role tối thiểu.

Mở từng file trong SSMS, kết nối đúng SQL Server instance, nhấn **Execute (F5)**. Script tự `USE` database cần thao tác. Chạy từng file một, theo đúng thứ tự; không bôi đen chỉ một phần trừ khi đang demo từng câu. Trong cấu hình một instance, dùng các file `_Local` cho query, kiểm tra phân mảnh và đồng bộ; không cần thiết lập Linked Server.

> Chạy lại: script schema không phải migration idempotent; xóa database demo hoặc dùng database mới trước khi chạy lại bước 1–3. Script dữ liệu mẫu cũng được thiết kế cho lần nạp đầu.

### Lỗi thường gặp

- **`CREATE DATABASE permission denied`:** đăng nhập bằng Windows/SQL login có quyền tạo database hoặc nhờ quản trị viên cấp quyền trong lúc cài.
- **`There is already an object named...`:** script đã chạy trước đó; không chạy lặp phần tạo schema/seed trên database cũ.
- **`Invalid object name` hoặc không thấy database:** kiểm tra đã chạy theo đúng thứ tự `00` → `01` → `02` → `03`, và kết nối đúng instance.
- **Không tìm thấy `LS_NORTH`/Linked Server:** đang chạy nhầm file nhiều máy; chuyển sang file có hậu tố `_Local`.
- **SQL Server Express:** truy vấn và thủ tục vẫn demo được, nhưng SQL Server Agent thường không có; chạy thủ tục đồng bộ thủ công bằng `EXEC` thay vì lên lịch job.

## 7. Giải thích các truy vấn minh họa

`05_Distributed_Queries_Local.sql` (một instance) và `05_Distributed_Queries.sql` (Linked Server/nhiều instance) gồm:
- Q1: lọc vận đơn đang hoạt động tại từng site rồi `UNION ALL` kết quả; truy vấn có thể đẩy điều kiện lọc xuống site.
- Q2: đếm vận đơn quá hạn tại từng site, trả về số liệu tổng hợp nhỏ thay vì chuyển toàn bộ dòng về trung tâm.
- Q3: truy vết lịch sử một vận đơn qua các mảnh sự kiện. Mẫu minh họa union ba kho; trong vận hành nên định vị site trước để chỉ hỏi đúng site cần thiết.
- Q4: tổng hợp tải theo trạng thái tại site rồi hợp nhất kết quả.

`09_Center_Snapshot_Sync_Local.sql` cung cấp đồng bộ báo cáo một chiều bằng database 3-part names. `09_Center_Snapshot_Sync.sql` là bản Linked Server cho nhiều instance. `10_Create_Sync_Job_Agent_Template.sql` lên lịch chạy thủ tục (không dùng được trên Express).

### Java scheduled jobs (profile một instance)

`12_Java_Scheduled_Jobs_Local.sql` tạo hai job trong `LOGISTICS_CENTER`: `REFRESH_SNAPSHOT` gọi `usp_RefreshShipmentSnapshot` mỗi 60 giây và `SCAN_OVERDUE` gọi `usp_ScanOverdueShipmentAlerts` mỗi 30 giây. Các khoảng lịch có thể đổi tại `dbo.JobDefinition`. Java chỉ poll hàng đợi, claim job và gọi procedure theo `JobCode`; việc đọc/ghi nghiệp vụ chạy hoàn toàn trong SQL Server. Hàng đợi lưu trạng thái lịch sử và lease 10 phút để job đang chạy có thể được nhận lại sau khi worker dừng bất thường.

Yêu cầu JDK 17+ và Maven. Từ thư mục `java-job-runner`, đặt mật khẩu SQL Server qua biến môi trường `DB_PASSWORD` (tùy chọn `DB_USER`, `DB_URL`, `JOB_POLL_SECONDS`) rồi chạy:

```powershell
$env:DB_PASSWORD = 'your-sql-password'
mvn compile exec:java
```

Mặc định kết nối `localhost:14331` tới `LOGISTICS_CENTER`, phù hợp container demo hiện tại. Có thể sửa lịch chạy trực tiếp trong SQL, ví dụ:

```sql
UPDATE LOGISTICS_CENTER.dbo.JobDefinition
SET IntervalSeconds = 10, NextRunAtUtc = SYSUTCDATETIME()
WHERE JobCode = 'SCAN_OVERDUE';
```

Theo dõi kết quả bằng `SELECT JobQueueID,JobCode,Status,Attempt,StartedAtUtc,FinishedAtUtc,ResultNote FROM LOGISTICS_CENTER.dbo.JobQueue ORDER BY JobQueueID DESC;` và `SELECT * FROM LOGISTICS_CENTER.dbo.ShipmentAlert WHERE IsActive=1;`. Không chạy script điều phối job trong profile nhiều instance; các procedure hiện dùng tên database 3 phần trên cùng SQL Server.

### Demo dữ liệu nhận từ hệ thống ngoài

`13_External_Interface_Demo_Local.sql` mô phỏng đối tác gọi API gửi JSON vào `LOGISTICS_CENTER.dbo.ExternalShipmentInbox`. Mỗi message được định danh bằng `(PartnerCode, MessageID)` để chống nhận trùng. Procedure `usp_ProcessExternalShipmentInbox` parse và validate JSON, đổi mốc ISO-8601 sang `datetime2`, sau đó tạo/cập nhật `Shipment`, thêm `Package` và `ShipmentEvent` tại database kho. Nếu mã vận đơn đã thuộc kho khác, phải đi qua workflow bàn giao; inbox sẽ lưu message bị từ chối để đối soát.

Script mẫu tự gửi 3 message: hai message hợp lệ tạo vận đơn `EXT-N-2026-001` và `EXT-C-2026-002`, một message dùng CustomerID không tồn tại để demo trạng thái `REJECTED`. Xem log tại `SELECT InboxID,PartnerCode,MessageID,ProcessStatus,ResultMessage FROM LOGISTICS_CENTER.dbo.ExternalShipmentInbox ORDER BY InboxID;`. Chạy lại script không tạo trùng message do khóa đối tác/message; để gửi message thử mới, gọi `usp_ReceiveExternalShipmentMessage` với MessageID khác rồi chạy `usp_ProcessExternalShipmentInbox`.

Các câu lệnh là minh họa. Khi Linked Server chưa cấu hình, thay 4-part names bằng `DatabaseName.dbo.TableName` để chạy trên cùng instance.

## 8. Kịch bản demo trên SSMS (5–10 phút)

### Chuẩn bị trước buổi demo

1. Mở SSMS và kết nối SQL Server Database Engine bằng Windows Authentication hoặc tài khoản SQL của bạn.
2. Trong Object Explorer, xác nhận server/instance đang kết nối đúng; chỉ cần quyền tạo database khi cài lần đầu.
3. Chạy lần lượt `00_Create_Databases.sql`, `01_Create_Schema.sql`, `02_Seed_Data.sql`, `03_Site_Sample_Data.sql` bằng F5. Chờ thông báo `Commands completed successfully` sau mỗi script.
4. Chạy tiếp `11_Shipment_Handover_Local.sql`, `06_Local_Programmability.sql`, `05_Distributed_Queries_Local.sql`, `09_Center_Snapshot_Sync_Local.sql`, `12_Java_Scheduled_Jobs_Local.sql`, `13_External_Interface_Demo_Local.sql`, rồi `07_Fragmentation_Checks_Local.sql`.
5. Trong Object Explorer bấm Refresh ở Databases; cần thấy `LOGISTICS_CENTER`, `LOGISTICS_NORTH`, `LOGISTICS_CENTRAL`, `LOGISTICS_SOUTH`.

Nếu SSMS báo database đã tồn tại khi chạy lại, đây là bộ script cài lần đầu. Dùng database mới hoặc xóa riêng các database demo rồi chạy lại; việc xóa sẽ mất dữ liệu trong chúng. Không chạy lặp `01`–`03` trên dữ liệu đang cần giữ.

### Trình tự trình bày trực tiếp

1. **Giới thiệu phân tán:** cho thấy bốn database tương ứng bốn site logic; nêu mỗi kho là nơi ghi chính vận đơn, trung tâm tập hợp báo cáo.
2. **Cho xem dữ liệu nằm tại các kho:** chạy trong cửa sổ query:

```sql
SELECT 'NORTH' AS SiteName, ShipmentID, CurrentStatus, CurrentSiteID
FROM LOGISTICS_NORTH.dbo.Shipment
UNION ALL
SELECT 'CENTRAL', ShipmentID, CurrentStatus, CurrentSiteID
FROM LOGISTICS_CENTRAL.dbo.Shipment
UNION ALL
SELECT 'SOUTH', ShipmentID, CurrentStatus, CurrentSiteID
FROM LOGISTICS_SOUTH.dbo.Shipment;
```

3. **Chạy truy vấn phân tán:** mở `05_Distributed_Queries_Local.sql`, chạy Q1–Q4 và giải thích Q2/Q4 chỉ đưa số liệu tổng hợp từ mỗi kho về trung tâm.
4. **Demo quy trình nghiệp vụ:** tạo vận đơn tại kho Bắc, ghi sự kiện rời kho, rồi yêu cầu kho Trung tiếp nhận:

```sql
DECLARE @ExpectedDeliveryAt datetime2(0) = DATEADD(day, 2, SYSUTCDATETIME());

EXEC LOGISTICS_NORTH.dbo.usp_CreateShipment
  @ShipmentID='SHP-N-DEMO-01', @CustomerID=1, @SiteID='NOR',
  @DestinationText=N'Đà Nẵng',
  @ExpectedDeliveryAt=@ExpectedDeliveryAt, @DeclaredWeightKg=4.5;

EXEC LOGISTICS_NORTH.dbo.usp_RecordShipmentEvent
  @ShipmentID='SHP-N-DEMO-01', @SiteID='NOR', @StatusCode='IN_TRANSIT',
  @Note=N'Xe rời kho trong buổi demo';

SELECT s.ShipmentID,s.CurrentStatus,e.EventAt,e.Note
FROM LOGISTICS_NORTH.dbo.Shipment s
JOIN LOGISTICS_NORTH.dbo.ShipmentEvent e ON e.ShipmentID=s.ShipmentID
WHERE s.ShipmentID='SHP-N-DEMO-01'
ORDER BY e.EventAt;

DECLARE @HandoverID bigint;
EXEC LOGISTICS_CENTER.dbo.usp_RequestShipmentHandover
  @ShipmentID='SHP-N-DEMO-01', @ToSiteID='CEN',
  @Note=N'Bàn giao vận đơn sang kho Trung', @HandoverID=@HandoverID OUTPUT;
EXEC LOGISTICS_CENTER.dbo.usp_AcceptShipmentHandover
  @HandoverID=@HandoverID, @Note=N'Kho Trung đã nhận hàng';

SELECT ShipmentID,CurrentSiteID,CurrentStatus
FROM LOGISTICS_CENTRAL.dbo.Shipment WHERE ShipmentID='SHP-N-DEMO-01';

SELECT SiteID,StatusCode,EventAt,Note
FROM LOGISTICS_CENTRAL.dbo.ShipmentEvent
WHERE ShipmentID='SHP-N-DEMO-01' ORDER BY EventAt;
```

5. **Demo đồng bộ báo cáo:** chạy `EXEC LOGISTICS_CENTER.dbo.usp_RefreshShipmentSnapshot;`, rồi kiểm tra `SELECT ShipmentID,CurrentSiteID,CurrentStatus FROM LOGISTICS_CENTER.dbo.Shipment WHERE ShipmentID='SHP-N-DEMO-01';`. Kết quả cần là site `CEN`, trạng thái `RECEIVED`. Giải thích snapshot chỉ đổi sau khi gọi procedure refresh.
6. **Chứng minh phân mảnh:** chạy `07_Fragmentation_Checks_Local.sql`. Với seed ban đầu cần thấy `MissingFromFragments=0`, `NotInGlobalSnapshot=0`, `RowsOutsidePredicate=0` ở từng site và không có hàng nào được trả bởi truy vấn tìm khóa trùng. Sau khi tạo vận đơn demo, đồng bộ snapshot lại rồi chạy kiểm tra lần nữa.
7. **Chứng minh phân mảnh dọc:** ở cuối script 07 có phép join `Customer` với `CustomerContact` bằng `CustomerID` để phục hồi dữ liệu khách hàng.
8. **Chụp minh chứng:** chụp Object Explorer có bốn database, kết quả query Q1/Q2, lịch sử sự kiện, snapshot trung tâm và bảng kiểm tra phân mảnh; đưa vào Document/Present.

### Demo cảnh báo và đo truy vấn

- Cảnh báo vận đơn quá hạn: `SELECT * FROM LOGISTICS_NORTH.dbo.vw_OverdueShipments;` (seed có vận đơn quá hạn).
- Báo cáo theo site: `EXEC LOGISTICS_NORTH.dbo.usp_SiteShipmentSummary;`.
- Để xem kế hoạch thực thi trong SSMS, bật **Include Actual Execution Plan** bằng `Ctrl+M`, sau đó Execute. Có thể bật `SET STATISTICS IO, TIME ON;` trước truy vấn và tắt bằng `SET STATISTICS IO, TIME OFF;` sau đó.
- Dữ liệu demo ít nên chỉ dùng để chứng minh câu lệnh chạy và luồng dữ liệu, không đại diện benchmark hiệu năng production. Không khẳng định số liệu hiệu năng lớn từ dataset nhỏ.

### Nếu nhóm có nhiều máy SQL Server

Với nhiều instance trên cùng máy, dùng đúng bộ `multi_instance_same_host/README_MultiInstance.md`; bộ này có script cài database/schema riêng theo instance, tạo alias, login read-only và test kết nối. `04_Linked_Server_Template.sql` ở thư mục gốc chỉ là mẫu tham khảo cũ. Không tắt firewall; chỉ cho phép kết nối cần thiết.

## 9. Stored procedure, trigger, security, indexes

- `usp_CreateShipment` tạo vận đơn và sự kiện khởi tạo trong một transaction.
- `usp_RecordShipmentEvent` cập nhật trạng thái/site chịu trách nhiệm và ghi sự kiện trong một transaction sau khi site nhận bàn giao.
- `usp_RequestShipmentHandover` ghi yêu cầu bàn giao và sự kiện rời kho; kho gửi vẫn là chủ sở hữu cho tới khi kho nhận xác nhận.
- `usp_AcceptShipmentHandover` chuyển vận đơn, kiện hàng và lịch sử sự kiện sang kho nhận trong transaction cục bộ; từ chối bàn giao nếu vận đơn còn liên kết trong `TripShipment`.
- `usp_CancelShipmentHandover` hủy yêu cầu đang chờ và phục hồi trạng thái trước yêu cầu tại kho gửi.
- `usp_UpdateDeliveryDeadline` cập nhật hạn giao; không xóa lịch sử sự kiện.
- `vw_OverdueShipments` lọc vận đơn quá hạn tại site.
- `usp_SiteShipmentSummary` tổng hợp trạng thái/trễ hạn trong site.
- `usp_RefreshShipmentSnapshot` ở database trung tâm đồng bộ một chiều dữ liệu vận đơn cho báo cáo.
- `TR_ShipmentEvent_ValidateSite` chấp nhận site gốc/hiện tại và các site có trong lịch sử bàn giao đã được ghi tại trung tâm, để giữ được sự kiện lịch sử khi chuyển vận đơn.
- `08_Permissions_Template.sql` cấp quyền theo role, tránh mặc định `db_owner` cho người vận hành.
- Index được tạo theo các truy vấn tra cứu vận đơn, timeline sự kiện, và danh sách chuyến theo site.

## 10. Đo hiệu năng và kết quả cần lưu cho báo cáo

Trên mỗi câu truy vấn, ghi lại: thiết lập instance/site, số dòng trả về, thời gian elapsed, logical reads nếu có, execution plan và thời điểm đo. So sánh ít nhất một truy vấn trước/sau khi thêm index hoặc giữa truy vấn kéo toàn dữ liệu và truy vấn lọc/tổng hợp tại site. Thực hiện nhiều lần với cùng tập dữ liệu và báo cáo cách đo; không ghi số liệu giả định như kết quả chạy thật.

## 11. Dùng project làm nguồn cho tài liệu nhóm

- **Document:** lấy kiến trúc, ERD từ bảng/khóa, bảng tần suất truy cập, phân mảnh/định vị/nhân bản, chứng minh completeness/reconstruction/disjointness, lược đồ cục bộ, SQL và kết quả đo.
- **Present:** dùng sơ đồ kiến trúc, luồng vận đơn, demo query liên site, ảnh kết quả và kết luận hiệu năng.
- **Others:** ghi tiến độ triển khai, phân công, nội dung họp và vấn đề cấu hình môi trường; không đưa credential hoặc dữ liệu cá nhân thật.
- **Kiểm tra giữa kỳ:** project cung cấp ví dụ để trình bày so sánh centralized/distributed, quy trình thiết kế, ba dạng phân mảnh và truy vấn phân tán. Phần lý thuyết cần nhóm tự diễn giải; script không thay thế bài viết.

## 12. Rà soát mức độ đáp ứng BTL mẫu

Project có các thành phần SQL để minh họa schema, phân mảnh, truy vấn liên database, trigger/procedure và đồng bộ báo cáo. Để nói project tương đương đầy đủ với bản triển khai mẫu Nhóm 06, nhóm cần hoàn thành thêm các mục môi trường dưới đây và không trình bày phần chưa chạy như đã hoàn tất.

| Tiêu chí mẫu | Trạng thái hiện tại | Việc cần làm để có minh chứng cuối |
|---|---|---|
| Thiết kế schema, site, dữ liệu mẫu | Có script `00`–`03`; site là giả định logistics | Chốt nghiệp vụ/site với giảng viên và chạy script |
| Phân mảnh ngang/dọc/dẫn xuất, kiểm tra đúng đắn | Có script checks và phép tái thiết | Chạy trong SSMS, chụp kết quả thật; mô tả giới hạn event/ownership |
| Định vị dữ liệu trên nhiều site | Có profile nhiều instance cùng host; `_Local` là dự phòng trong một instance | Chạy mỗi database site ở instance riêng và lưu ảnh kết nối |
| Kết nối Linked Server | Có bộ triển khai nhiều instance cùng host, script alias và test query; chưa xác nhận trên máy nhóm | Cấu hình port/login, chạy test kết nối trên máy nhóm và chụp kết quả |
| Nhân bản/đồng bộ | Có snapshot pull từ kho về trung tâm và tùy chọn SQL Agent; không có SQL Replication Publisher/Subscriber | Nếu giảng viên yêu cầu replication như bài mẫu, cấu hình replication riêng; nếu không, gọi đúng là đồng bộ snapshot một chiều |
| View, trigger, procedure, phân quyền | Có mẫu SQL; programmability cài trên NORTH mặc định | Chạy và điều chỉnh `USE`/login theo từng site; lưu kết quả kiểm tra |
| Tối ưu truy vấn và số liệu đo | Có truy vấn, index và hướng dẫn đo; dataset seed nhỏ | Chạy `Ctrl+M`, Statistics IO/TIME, ghi kết quả thật; tránh kết luận benchmark production |
| Firewall/VPN/triển khai mạng | Chưa tự cấu hình trong project | Ghi môi trường nhóm dùng; giới hạn kết nối, không tắt firewall |

**Kết luận Linked Server:** với lựa chọn của nhóm là nhiều instance cùng máy, cần dùng Linked Server cho truy vấn giữa CTR và ba kho. Script đã có trong `multi_instance_same_host/06_Create_Linked_Servers.sql`; phải chạy `07_Test_Linked_Servers.sql` thành công để xác nhận. Linked Server không tự đồng bộ dữ liệu.

## 13. Ma trận đối chiếu mẫu BTL và bài giữa kỳ

| Hạng mục | Tệp/script |
|---|---|
| Phân tích hệ thống/site và schema | README, ERD có thể dựng từ `01_Create_Schema.sql` |
| Phân mảnh ngang/dẫn xuất, định vị | README mục 5, `07_Fragmentation_Checks.sql` |
| Phân mảnh dọc, tái thiết bằng khóa | `Customer`, `CustomerContact`, `07_Fragmentation_Checks.sql` |
| Đồng bộ/nhân bản | `02_Seed_Data.sql` khởi tạo/copy danh mục; `09` đồng bộ một chiều; `10` tùy chọn lên lịch. Đây chưa phải Publisher/Subscriber replication |
| Cài đặt một instance, schema, sample data | `00`–`03` |
| Cài đặt nhiều instance cùng một máy | `multi_instance_same_host/` |
| Truy vấn liên database một instance / Linked Server nhiều instance | `05_*`, `04` |
| Trigger, thủ tục tạo/cập nhật/nghiệp vụ, indexes, permissions | `01`, `06`, `08` |
| Bàn giao vận đơn trong profile local | `11_Shipment_Handover_Local.sql` |
| Kiểm tra tính đúng đắn, tối ưu | `07`, `05`, mục 9 README |
| Câu 1–4 giữa kỳ | README mục 5, 7, 9, 10; chạy các query để chụp kết quả thật |

## 14. Giới hạn và việc cần hoàn thiện theo yêu cầu nhóm

Bộ nhiều instance đã có scripts cài đặt riêng theo site, tạo Linked Server và kiểm tra. Chúng chưa được thực thi trên instance của nhóm. Cấu hình bốn instance trên cùng máy vẫn cần cài/khởi động đủ service, đặt port và login; chạy `07_Test_Linked_Servers.sql` thành công trước khi báo cáo rằng kết nối đã hoạt động.

Đây là bản mô phỏng học tập, không phải hệ thống vận tải production. Luồng bàn giao hiện chỉ atomic trong profile `_Local`, nơi các database cùng một SQL Server instance; không dùng transaction này như bằng chứng atomic giữa nhiều instance. Profile nhiều instance cần thêm outbox/saga, retry và đối soát ownership. Chưa có ứng dụng nhập liệu, xác thực người dùng cuối, tích hợp GPS thật, tự động giải quyết xung đột hoặc replication liên tục. Cần thay tên site, SLA, quy tắc giao nhận, workload, dữ liệu mẫu và số liệu đo theo yêu cầu thực tế của nhóm. Không tắt firewall; chỉ mở kết nối cần thiết, giới hạn nguồn truy cập và dùng thông tin xác thực riêng.
