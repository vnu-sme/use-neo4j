# OCL2Cypher Plugin

Module `ocl2cypher` cung cấp plugin cho **USE 7.1.0**, hỗ trợ:

- Nạp mô hình UML/OCL từ `.use`, dữ liệu đối tượng từ `.soil` và invariant từ `.ocl` tùy chọn.
- Chuyển invariant OCL thành truy vấn **Cypher 5**.
- Nạp graph vào Neo4j và tìm ID các đối tượng vi phạm invariant.
- Đối chiếu tập ID vi phạm giữa USE và Neo4j.
- Xem graph, xuất Cypher và báo cáo kết quả.

Phạm vi biên dịch là invariant `context ... inv ...`; query trả ID đối tượng vi phạm. Các biểu thức số, Boolean và collection được dùng bên trong invariant. API VALUE query độc lập đã được loại bỏ.

Plugin chạy bên trong USE. Các lệnh PowerShell dưới đây được thực hiện từ
**thư mục `ocl2cypher`**, nơi chứa README này. Cần giữ module trong toàn bộ
repository vì quá trình build sử dụng các module USE ở thư mục cha.

## 1. Yêu cầu môi trường

- **JDK 21 trở lên**: đặt `JAVA_HOME` và thêm thư mục `bin` vào `PATH`.
- **Maven 3.9 trở lên**: thêm thư mục `bin` của Maven vào `PATH`.
- **Neo4j 5.26** cho demo, có bật Bolt và database `neo4j`.
- Internet cho lần Maven tải thư viện đầu tiên.
- Docker Desktop nếu chọn cách chạy Neo4j bằng Docker.

Kiểm tra môi trường:

```powershell
java -version
javac -version
mvn -version
```

Cả Java và JDK mà Maven sử dụng phải từ phiên bản 21. Xem
[README repository](../README.md) để tải mã nguồn và cài đặt môi trường.

## 2. Build và chạy USE cùng plugin

Từ thư mục `ocl2cypher`, build các module cần thiết và tạo bản phân phối USE:

```powershell
mvn -f ..\pom.xml -pl rtl,use-core,use-gui,ocl2cypher,use-assembly -am "-Dmaven.test.skip=true" install
```

Kết quả phải là `BUILD SUCCESS`. Lệnh này bỏ qua biên dịch/chạy test;
cách kiểm tra riêng nằm ở mục 7. Các file được tạo:

```text
target/ocl2cypher-7.1.0.jar
../use-assembly/target/use-7.1.0.zip
../use-assembly/target/use-7.1.0.tar.gz
```

Giải nén và mở USE:

```powershell
Expand-Archive -LiteralPath ..\use-assembly\target\use-7.1.0.zip -DestinationPath ..\use-assembly\target\unpacked
..\use-assembly\target\unpacked\use-7.1.0\bin\use.bat
```

Plugin được đóng gói sẵn trong `use-7.1.0/lib/plugins/ocl2cypher-7.1.0.jar`.
Khi triển khai build mới, dùng thư mục giải nén mới để tránh trộn với bản cũ.

Nếu đã có USE tương thích và chỉ cần build lại plugin:

```powershell
mvn -f ..\pom.xml -pl ocl2cypher -am "-Dmaven.test.skip=true" install
```

Đóng USE, chép `target/ocl2cypher-7.1.0.jar` vào `lib/plugins` của bản USE
đang dùng rồi mở lại. Chỉ giữ một phiên bản `ocl2cypher-*.jar` trong thư mục này.

Để triển khai sang máy khác, sao chép và giải nén bản ZIP, cài Java 21 trở lên,
chạy `bin/use.bat` trên Windows hoặc `bin/use` trên Linux/macOS. Máy chạy không
cần Maven. Sao chép thêm file mô hình, SOIL và OCL cần dùng từ `../example`.

## 3. Khởi động Neo4j

Có thể dùng Neo4j Desktop/Server đã cài. Nếu dùng Docker, mở Docker Desktop rồi chạy:

```powershell
docker volume create ocl2cypher-data
docker run --name ocl2cypher-neo4j -d `
  -p 127.0.0.1:7474:7474 -p 127.0.0.1:7687:7687 `
  -e NEO4J_AUTH=neo4j/ocl2cypher-demo-2026 `
  -v ocl2cypher-data:/data neo4j:5.26
docker logs ocl2cypher-neo4j
```

Chờ DBMS khởi động, mở <http://localhost:7474> và kiểm tra `RETURN 1 AS ok;`.
Thông tin kết nối cho demo:

```text
URI       bolt://localhost:7687
Database  neo4j
User      neo4j
Password  ocl2cypher-demo-2026
```

Nếu dùng DBMS có sẵn, nhập thông tin tương ứng của bạn. Plugin kết nối tới
database đã tồn tại; mật khẩu trên chỉ dành cho demo cục bộ.

Nếu đã tạo container, các lần sau dùng `docker start ocl2cypher-neo4j`.
Dùng `docker stop ocl2cypher-neo4j` để dừng; dữ liệu vẫn nằm trong volume.

## 4. Nạp dữ liệu và kiểm tra invariant

Trong USE, mở:

```text
Plugins -> OCL2Cypher -> Open Tool
```

1. Nhập thông tin Neo4j, bấm **Connect**.
2. Chọn **USE File** (`.use`) và **SOIL File** (`.soil`).
3. Nếu invariant nằm ở file riêng, chọn **OCL File (optional)** (`.ocl`).
   Để trống nếu invariant đã có trong `.use`.
4. Bấm **Load Graph into Neo4j**, chờ nạp xong.
5. Chọn một invariant, bấm **2. Compile OCL** rồi **Translate OCL**.
6. Xem query trong Cypher editor, bấm **3. Execute Query**.
7. Xem tập ID đối tượng vi phạm và kết quả đối chiếu trong **Query Results / Text / JSON**.

![Giao diện OCL2Cypher](../img/overview.png)

| Kết quả | Ý nghĩa |
|---|---|
| Tập ID rỗng | Không có đối tượng vi phạm invariant đang kiểm tra |
| `PASS` | USE và Neo4j trả cùng tập ID vi phạm |
| `MISMATCH` | Hai tập ID khác nhau |
| `UNAVAILABLE` | Chưa thực hiện được bước đối chiếu với USE |

`PASS` vẫn có thể đi cùng tập vi phạm khác rỗng: hai bộ đánh giá cùng phát hiện lỗi.
Khi đổi snapshot, nạp lại graph trước khi chạy query.

## 5. Demo Families

Chọn các file sau; đường dẫn tính từ thư mục `ocl2cypher`:

| Trường | File |
|---|---|
| USE File | `../example/families-to-persons-correctness-case-study/families/families.use` |
| SOIL File | `../example/families-to-persons-correctness-case-study/families/instances/regular.soil` |
| OCL File | Để trống |

Nạp graph, chọn **HasMother**, thực hiện Compile → Translate → Execute:

- `regular.soil`: tập ID vi phạm rỗng, đối chiếu `PASS`.
- Đổi sang `mixed.soil` cùng thư mục `instances`, nạp lại và chạy lại:
  tập ID vi phạm là **`family_0`, `family_2`**, đối chiếu vẫn `PASS`.

Kết quả tham chiếu: [regular-expected.csv](../example/families-to-persons-correctness-case-study/families/instances/regular-expected.csv)
và [mixed-expected.csv](../example/families-to-persons-correctness-case-study/families/instances/mixed-expected.csv).
Xem thêm [các case study và snapshot](../example/INSTANCES.md).

## 6. Xem graph và xuất kết quả

- **Graph View**: ban đầu hiển thị các lớp; bấm node để mở tối đa 32 node kề mỗi lượt, bấm lại để mở tiếp. Kéo node để di chuyển, kéo nền để dịch khung nhìn, cuộn để zoom và dùng **Fit** để xem toàn bộ phần đã mở. Nút **Schema** quay về danh sách lớp.
- **Copy**: sao chép query đã gắn giá trị tham số để chạy trong Neo4j Browser.
- **Export generated Cypher**: xuất query ra `.cypher`.
- **Export comparison result**: lưu báo cáo đối chiếu.

Khi dán query sang Neo4j Browser, dùng **Copy** hoặc **Export** để tránh thiếu
tham số `$__ocl...` trong query nội bộ.

## 7. Kiểm tra tự động

Sau bước build/install ở mục 2, chạy từ thư mục `ocl2cypher`:

```powershell
$env:OCL2CYPHER_EXPERIMENT_LIVE = 'false'
mvn "-Dtest=ExampleCorpusExperimentIT" "-Docl2cypher.allSnapshots=true" test
```

Demo này không cần Neo4j hoặc GUI. Kết quả mong đợi: `BUILD SUCCESS`,
564 lượt đối chiếu USE–Core–Q khớp nhau và `failureCount = 0`.
Các trường hợp từ chối và ngoài phạm vi được báo riêng.

Để chạy thêm trên Neo4j, dùng database dành cho thử nghiệm:

```powershell
$env:NEO4J_URI = 'bolt://localhost:7687'
$env:NEO4J_DB = 'neo4j'
$env:NEO4J_USER = 'neo4j'
$env:NEO4J_PASSWORD = 'ocl2cypher-demo-2026'
$env:OCL2CYPHER_EXPERIMENT_LIVE = 'true'
mvn "-Dtest=ExampleCorpusExperimentIT" "-Docl2cypher.allSnapshots=true" test
Remove-Item Env:\OCL2CYPHER_EXPERIMENT_LIVE
```

Runner tạo dữ liệu trong namespace thử nghiệm riêng và dọn các namespace đó.
Báo cáo nằm dưới `target/experiments/`, gồm `summary.json`, CSV, query `.cypher`
và tập ID `.ids.tsv`. Chạy local không được tính là bằng chứng đã chạy Neo4j.

Toàn bộ regression (`mvn test`) còn cần fixture trong `../research/Case Study`
không được đưa lên nhánh này. Với bản clone từ GitHub, dùng demo phía trên.
Chi tiết: [quy trình thực nghiệm](EXPERIMENT.adoc).

## 8. Xử lý lỗi thường gặp

| Hiện tượng | Cách xử lý |
|---|---|
| Build báo sai phiên bản Java | Kiểm tra `java`, `javac`, `mvn -version` đều dùng JDK 21 trở lên |
| Không thấy menu OCL2Cypher | Kiểm tra JAR trong `lib/plugins` của đúng bản USE đang mở và khởi động lại USE |
| Không kết nối được Neo4j | Kiểm tra DBMS đang chạy, cổng Bolt, database và tài khoản |
| Docker báo trùng tên container | Nếu đã tạo trước đó, dùng `docker start ocl2cypher-neo4j` |
| Docker báo cổng đang được dùng | Dùng Neo4j đang chạy hoặc đổi cổng host và URI tương ứng |
| Nút chức năng chưa được bật | Thực hiện Connect → Load Graph → chọn invariant → Compile → Translate |
| Query thiếu tham số khi chạy ngoài plugin | Dùng **Copy** hoặc **Export** |
| Biểu thức bị từ chối | Đọc diagnostic; plugin chỉ hỗ trợ phạm vi OCL đã hiện thực |

### Encoding graph 7.5

Hai vai trò typing dùng chung kiểu cạnh `InstanceOf`, phân biệt bằng nhãn node:

```text
(Object)         -[:InstanceOf]-> (UmlClass)
(AttributeValue) -[:InstanceOf]-> (Attribute)
```

Codec dùng các định danh `ocl-boolean`, `ocl-integer-decimal`, `ocl-real-decimal`,
`ocl-string`, `ocl-object-reference`, không có hậu tố phiên bản.

Sau khi cập nhật plugin, nạp lại `.use`/`.soil` bằng **Load Graph**, rồi
**Compile → Translate** để sinh query mới. Load Graph thay dữ liệu do OCL2Cypher
quản lý trong namespace tương ứng bằng encoding 7.5. Query và graph encoding cũ
không được dùng lẫn với bản mới; Execute báo `GRAPH_ENCODING_MISMATCH` nếu graph
chưa được nạp lại. Không cần xóa thủ công toàn bộ database.

## 9. Cấu trúc module

| Đường dẫn | Nội dung |
|---|---|
| [`src/main/java`](src/main/java) | Mã Java: frontend, Core/Q, sinh Cypher, Neo4j và GUI |
| [`src/main/resources`](src/main/resources) | Khai báo plugin `useplugin.xml` và manifest |
| [`src/test`](src/test) | Kiểm thử và đối chiếu kết quả |
| [`scripts`](scripts) | Lệnh hỗ trợ chạy thực nghiệm |
| [`pom.xml`](pom.xml) | Phụ thuộc và cấu hình build Maven |
| [`SOURCE-STRUCTURE.md`](SOURCE-STRUCTURE.md) | Mô tả cấu trúc mã nguồn |
| [`EXPERIMENT.adoc`](EXPERIMENT.adoc) | Quy trình thực nghiệm và định dạng bằng chứng |
