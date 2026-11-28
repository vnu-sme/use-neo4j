# OCL2Cypher

OCL2Cypher là plugin cho **USE 7.1.0** (UML-based Specification Environment).
Plugin dịch các invariant OCL của mô hình UML/OCL thành truy vấn **Cypher 5**,
chạy truy vấn đó trên **Neo4j**, rồi đối chiếu kết quả với chính USE.

- Nạp mô hình `.use`, dữ liệu đối tượng `.soil` và (tùy chọn) invariant bổ sung `.ocl`.
- Biến mô hình và dữ liệu thành một property graph rồi ghi vào Neo4j.
- Dịch invariant `context C inv I: …` thành truy vấn Cypher trả về ID các đối tượng vi phạm.
- Chạy truy vấn trên Neo4j, đánh giá cùng invariant bằng USE, so sánh hai tập vi phạm (`PASS` / `MISMATCH`).
- Xem graph, sao chép hoặc xuất truy vấn Cypher và báo cáo.

Tính đúng của phép dịch được chứng minh bằng Isabelle/HOL (mục 8).

![Giao diện OCL2Cypher sau khi chạy một invariant](../img/ocl2cypher-workflow.png)

## Mục lục

1. [Cấu trúc repository](#1-cấu-trúc-repository)
2. [Yêu cầu môi trường](#2-yêu-cầu-môi-trường)
3. [Cài đặt và build](#3-cài-đặt-và-build)
4. [Triển khai (deploy)](#4-triển-khai-deploy)
5. [Khởi động Neo4j](#5-khởi-động-neo4j)
6. [Chạy plugin](#6-chạy-plugin)
7. [Demo](#7-demo)
8. [Kiểm chứng](#8-kiểm-chứng)
9. [Xử lý lỗi thường gặp](#9-xử-lý-lỗi-thường-gặp)
10. [Tài liệu tham khảo](#10-tài-liệu-tham-khảo)

## 1. Cấu trúc repository

Module `ocl2cypher` (thư mục chứa README này):

| Đường dẫn | Nội dung |
|---|---|
| [`src/main/java`](src/main/java) | Mã nguồn: đọc USE/SOIL, biên dịch OCL → Core → Q → Cypher, thực thi Neo4j, giao diện plugin |
| [`src/main/resources`](src/main/resources) | Khai báo plugin cho USE (`useplugin.xml`) và manifest |
| [`src/test`](src/test) | Kiểm thử và thực nghiệm đối chiếu kết quả |
| [`references`](references) | Bài báo, đặc tả tham khảo (PDF) và [danh mục](references/README.md) |
| [`scripts`](scripts) | Script PowerShell chạy thực nghiệm |
| [`pom.xml`](pom.xml) | Cấu hình build Maven |
| [`SOURCE-STRUCTURE.md`](SOURCE-STRUCTURE.md) | Mô tả chi tiết các package mã nguồn |
| [`EXPERIMENT.adoc`](EXPERIMENT.adoc) | Quy trình thực nghiệm và định dạng bằng chứng |

Các thư mục liên quan ở cấp repository (thư mục cha):

| Đường dẫn | Nội dung |
|---|---|
| `../rtl`, `../use-core`, `../use-gui`, `../use-assembly` | Mã nguồn USE 7.1.0 mà plugin build cùng |
| `../example` | Mô hình, snapshot và kết quả mong đợi dùng cho demo và thực nghiệm |
| `../Isabelle-HolIsL/isabelle_stage1` | Chứng minh tính đúng bằng Isabelle/HOL |

Module phải nằm trong toàn bộ repository vì quá trình build dùng các module USE ở thư mục cha.

## 2. Yêu cầu môi trường

| Thành phần | Phiên bản | Dùng cho |
|---|---|---|
| JDK | **21 trở lên** | Build và chạy USE + plugin |
| Maven | 3.9 trở lên | Build |
| Neo4j | 5.x (ví dụ 5.26 qua Docker, hoặc Neo4j Desktop) | Chạy truy vấn |
| Docker Desktop | bất kỳ | Chỉ khi chạy Neo4j bằng Docker |
| Isabelle | 2025-2 | Chỉ khi kiểm tra lại chứng minh (mục 8.2) |

Lần build đầu cần Internet để Maven tải thư viện.

Kiểm tra (PowerShell):

```powershell
java -version
javac -version
mvn -version
```

Cả `java`, `javac` và JDK mà Maven dùng đều phải từ phiên bản 21.

## 3. Cài đặt và build

Tất cả lệnh dưới đây chạy trong **PowerShell**, từ thư mục `ocl2cypher`.

Build plugin, các module USE và gói phân phối USE:

```powershell
mvn -f ..\pom.xml -pl rtl,use-core,use-gui,ocl2cypher,use-assembly -am "-Dmaven.test.skip=true" install
```

Kết quả phải là `BUILD SUCCESS`, tạo ra:

```text
target/ocl2cypher-7.1.0.jar              plugin
../use-assembly/target/use-7.1.0.zip     USE kèm plugin (Windows)
../use-assembly/target/use-7.1.0.tar.gz  USE kèm plugin (Linux/macOS)
```

Lệnh trên bỏ qua kiểm thử để build nhanh; kiểm thử chạy riêng ở mục 8.1.

Khi chỉ sửa plugin và đã có bản USE tương thích, build lại riêng plugin:

```powershell
mvn -f ..\pom.xml -pl ocl2cypher -am "-Dmaven.test.skip=true" install
```

## 4. Triển khai (deploy)

### 4.1. Chạy USE kèm plugin trên máy build

```powershell
Expand-Archive -LiteralPath ..\use-assembly\target\use-7.1.0.zip -DestinationPath ..\use-assembly\target\unpacked
..\use-assembly\target\unpacked\use-7.1.0\bin\use.bat
```

Plugin đã được đóng gói sẵn tại `use-7.1.0/lib/plugins/ocl2cypher-7.1.0.jar`.
Khi triển khai một bản build mới, giải nén vào thư mục mới để không lẫn với bản cũ.

### 4.2. Cập nhật plugin cho một bản USE có sẵn

1. Đóng USE.
2. Chép `target/ocl2cypher-7.1.0.jar` vào thư mục `lib/plugins` của bản USE đó.
3. Chỉ giữ **một** file `ocl2cypher-*.jar` trong `lib/plugins`.
4. Mở lại USE.

### 4.3. Triển khai sang máy khác

1. Chép `use-7.1.0.zip` sang máy đích và giải nén.
2. Cài JDK/JRE 21 trở lên (máy đích không cần Maven).
3. Chạy `bin/use.bat` (Windows) hoặc `bin/use` (Linux/macOS).
4. Chép kèm các file `.use`, `.soil`, `.ocl` cần dùng, ví dụ từ `../example`.

## 5. Khởi động Neo4j

### Cách 1: Docker

```powershell
docker volume create ocl2cypher-data
docker run --name ocl2cypher-neo4j -d `
  -p 127.0.0.1:7474:7474 -p 127.0.0.1:7687:7687 `
  -e NEO4J_AUTH=neo4j/ocl2cypher-demo-2026 `
  -v ocl2cypher-data:/data neo4j:5.26
docker logs ocl2cypher-neo4j
```

Đợi DBMS khởi động, mở <http://localhost:7474> và chạy thử `RETURN 1 AS ok;`.
Các lần sau dùng `docker start ocl2cypher-neo4j`; dừng bằng `docker stop ocl2cypher-neo4j`
(dữ liệu vẫn được giữ trong volume).

Thông tin kết nối cho demo (mật khẩu chỉ dùng cho môi trường thử cục bộ):

```text
URI       bolt://localhost:7687
Database  neo4j
User      neo4j
Password  ocl2cypher-demo-2026
```

### Cách 2: Neo4j Desktop / Neo4j Server có sẵn

Tạo hoặc chọn một DBMS, bấm **Start**, rồi dùng Bolt URI, database, user và mật khẩu
của DBMS đó. Plugin kết nối vào database đã tồn tại, không tự tạo database.

## 6. Chạy plugin

Trong USE, mở **Plugins → OCL2Cypher → Open Tool**, hoặc bấm nút **OCL2Cypher** trên thanh công cụ.

### 6.1. Luồng làm việc

Thanh công cụ phía trên có 4 bước đánh số, thực hiện lần lượt. Mỗi nút chỉ bật khi bước trước đã xong.

| Bước | Thao tác | Kết quả |
|---|---|---|
| **1. Connect** | Nhập URI, Database, User, Password ở khung *Neo4j Connection*, bấm **1. Connect** | Hiện `Connected: <database>`; nút đổi thành **Disconnect** |
| **2. Load Graph** | Ở khung *Input Files*, chọn **USE File** (`.use`) và **SOIL File** (`.soil`) bằng **Browse**; **OCL File** để trống hoặc chọn `.ocl`. Bấm **2. Load Graph** | Graph được ghi vào Neo4j; *Graph View* hiện các lớp; *Invariants* liệt kê các invariant |
| Chọn invariant | Bấm nút radio của invariant cần kiểm tra (invariant đầu tiên được chọn sẵn) | Cypher và kết quả cũ (nếu có) được xóa |
| **3. Generate Cypher** | Bấm **3. Generate Cypher** | OCL được kiểm tra kiểu và dịch; truy vấn hiện trong *Cypher Editor* |
| **4. Execute Query** | Bấm **4. Execute Query** | Truy vấn chạy trên Neo4j, USE đánh giá cùng invariant, hai kết quả được so sánh |

Kết quả nằm ở khung *Result*:

- Tab **Text / JSON**: danh sách vi phạm, dòng `USE ↔ Neo4j comparison`, tập vi phạm của từng bên, thời gian chạy và truy vấn.
- Tab **Query Results**: bảng ID các đối tượng vi phạm, có ô lọc.

| Kết quả so sánh | Ý nghĩa |
|---|---|
| `PASS` | USE và Neo4j trả về **cùng** tập đối tượng vi phạm (tập đó có thể khác rỗng) |
| `MISMATCH` | Hai tập khác nhau; báo cáo liệt kê phần chỉ có ở mỗi bên |
| `UNAVAILABLE` | Không đánh giá được phía USE; xem thông báo kèm theo |

Tập vi phạm rỗng nghĩa là không đối tượng nào vi phạm invariant đang kiểm tra.

Phải bấm lại **2. Load Graph** khi đổi file USE/SOIL/OCL, hoặc sau khi Disconnect rồi Connect lại.

### 6.2. File OCL tùy chọn

File `.ocl` chỉ dùng để **thêm** invariant. Nội dung của nó được nối vào cuối file `.use`
dưới một mục `constraints`; các invariant trong `.use` vẫn được giữ. File chỉ nên chứa
các khai báo `context <Lớp> inv <Tên>: <biểu thức>`, dùng các lớp và thuộc tính đã có
trong `.use`, và **không trùng tên** với invariant sẵn có (nếu trùng, bước Load báo lỗi).

### 6.3. Các nút khác

| Nút | Chức năng |
|---|---|
| **Copy Cypher** | Sao chép truy vấn đã thay mọi tham số bằng giá trị cụ thể, để dán và chạy trực tiếp trong Neo4j Browser/Desktop |
| **Export Cypher…** | Lưu truy vấn đó ra file `.cypher` |
| **Export Result…** | Lưu báo cáo đối chiếu ra file `.txt` |
| **Schema** | Đưa *Graph View* về tổng quan các lớp |
| **+** / **−** | Phóng to / thu nhỏ graph |
| **Fit** | Thu phóng để thấy toàn bộ phần graph đang mở |
| **Legend** | Bật / tắt chú thích màu |

*Graph View* vẽ đúng property graph đã ghi vào Neo4j. Mỗi node là một hình tròn, tô màu theo vai trò:
lớp (`UmlClass`), thuộc tính (`Attribute`), đối tượng (`Object`), giá trị (`AttributeValue`).
Ban đầu chỉ hiện các lớp; bấm vào một node để mở tối đa 32 node kề, bấm lại để mở tiếp.
Kéo node để di chuyển, kéo nền để dịch khung nhìn, cuộn chuột để zoom.

Khi dán truy vấn sang Neo4j Browser, hãy dùng **Copy Cypher** hoặc **Export Cypher…**.
Văn bản trong *Cypher Editor* còn tham số `$__ocl…` nên không chạy được độc lập.
Database mà Neo4j Browser mở phải đã được nạp graph qua bước **2. Load Graph**.

## 7. Demo

### Demo Families

Đường dẫn tính từ thư mục `ocl2cypher`:

| Trường | File |
|---|---|
| USE File | `../example/families-to-persons-correctness-case-study/families/families.use` |
| SOIL File | `../example/families-to-persons-correctness-case-study/families/instances/regular.soil` |
| OCL File | để trống |

1. **1. Connect** tới Neo4j (mục 5).
2. **2. Load Graph**.
3. Chọn invariant **HasMother** → **3. Generate Cypher** → **4. Execute Query**.
   Kết quả mong đợi: tập vi phạm **rỗng**, so sánh `PASS`.
4. Đổi **SOIL File** sang `mixed.soil` (cùng thư mục `instances`), bấm lại **2. Load Graph**,
   chọn **HasMother**, Generate, Execute.
   Kết quả mong đợi: vi phạm **`family_0`, `family_2`**, so sánh vẫn `PASS`.

Kết quả tham chiếu cho mọi invariant:
[regular-expected.csv](../example/families-to-persons-correctness-case-study/families/instances/regular-expected.csv),
[mixed-expected.csv](../example/families-to-persons-correctness-case-study/families/instances/mixed-expected.csv).
Các case study và snapshot khác: [../example/INSTANCES.md](../example/INSTANCES.md).

## 8. Kiểm chứng

### 8.1. Kiểm thử tự động

Sau khi build ở mục 3, chạy từ thư mục `ocl2cypher` (không cần Neo4j hay giao diện):

```powershell
$env:OCL2CYPHER_EXPERIMENT_LIVE = 'false'
mvn "-Dtest=ExampleCorpusExperimentIT" "-Docl2cypher.allSnapshots=true" test
```

Kết quả mong đợi: `BUILD SUCCESS`, và trong `target/experiments/<runId>/summary.json`:

| Trường | Giá trị |
|---|---|
| `subjects` | 35 |
| `localUseCoreQComparisonsPassed` | 564 (mọi phép so sánh USE–Core–Q đều khớp) |
| `generatedQueries` | 564 |
| `expectedInvariantRejectionsPassed` / `boundaryRejectionsPassed` | 24 / 27 (các trường hợp phải bị từ chối đều bị từ chối) |
| `failureCount` | 0 |
| `status` | `PASS` |

Để chạy thêm trên Neo4j thật, dùng một database dành riêng cho thử nghiệm:

```powershell
$env:NEO4J_URI = 'bolt://localhost:7687'
$env:NEO4J_DB = 'neo4j'
$env:NEO4J_USER = 'neo4j'
$env:NEO4J_PASSWORD = 'ocl2cypher-demo-2026'
$env:OCL2CYPHER_EXPERIMENT_LIVE = 'true'
mvn "-Dtest=ExampleCorpusExperimentIT" "-Docl2cypher.allSnapshots=true" test
Remove-Item Env:\OCL2CYPHER_EXPERIMENT_LIVE
```

Runner tạo dữ liệu trong namespace thử nghiệm riêng và tự dọn sau khi chạy.
Báo cáo nằm dưới `target/experiments/`: `summary.json`, các file CSV, truy vấn `.cypher` và tập ID `.ids.tsv`.
Chi tiết: [EXPERIMENT.adoc](EXPERIMENT.adoc).

Toàn bộ regression (`mvn test`) còn cần fixture trong `../research/Case Study`, không có trên nhánh này;
với bản clone từ GitHub, dùng kiểm thử ở trên.

### 8.2. Chứng minh hình thức (Isabelle/HOL)

Thư mục `../Isabelle-HolIsL/isabelle_stage1` chứa session `UML_OCL_Graph_Verification` gồm 16 lý thuyết.
Định lý cuối cùng nằm trong `OclCypherCorrectness.thy`:

| Định lý | Nội dung |
|---|---|
| `ocl_cypher_expr_correct` | Với mọi biểu thức OCL đúng kiểu, đánh giá biểu thức Cypher sinh ra trên graph bằng đánh giá biểu thức OCL gốc trên snapshot |
| `ocl_cypher_correct` | Với snapshot hợp lệ và invariant biên dịch được: graph sinh ra hợp lệ, đối tượng ↔ node là song ánh, mọi đối tượng nhận cùng giá trị ở hai phía, và tập ID truy vấn Cypher trả về **bằng** tập vi phạm OCL |

Kiểm tra toàn bộ chứng minh bằng dòng lệnh (PowerShell, Windows; Isabelle cài tại `G:\Tools\Isabelle2025-2`, đổi theo máy của bạn):

```powershell
$env:HOME = '/tmp'
& 'G:\Tools\Isabelle2025-2\contrib\cygwin\bin\bash.exe' --login -c `
  "/cygdrive/g/Tools/Isabelle2025-2/bin/isabelle build -c -v -d <đường-dẫn-cygwin-tới>/Isabelle-HolIsL/isabelle_stage1 UML_OCL_Graph_Verification"
```

Trên Linux/macOS: `isabelle build -c -v -d ../Isabelle-HolIsL/isabelle_stage1 UML_OCL_Graph_Verification`.
Thành công khi mọi lý thuyết đạt `100%` và cuối log có `Finished UML_OCL_Graph_Verification`.

Mở trong Isabelle/jEdit để xem từng định lý:

```powershell
& 'G:\Tools\Isabelle2025-2\Isabelle2025-2.exe' -l HOL <đường-dẫn>\Isabelle-HolIsL\isabelle_stage1\OclCypherCorrectness.thy
```

Trong jEdit: tick **Continuous checking**, mở panel **Theories** và tick `OclCypherCorrectness`,
đợi hết nền hồng, rồi đặt con trỏ sau `qed` của định lý để xem kết quả trong panel **Output**.

Phạm vi: chứng minh dùng ngữ nghĩa Cypher ở mức cây cú pháp (AST). Bước in truy vấn thành chuỗi
và việc thực thi bên trong Neo4j được kiểm chứng bằng thực nghiệm (mục 8.1), không bằng chứng minh.

## 9. Xử lý lỗi thường gặp

| Hiện tượng | Cách xử lý |
|---|---|
| Build báo sai phiên bản Java | Kiểm tra `java`, `javac`, `mvn -version` đều dùng JDK 21 trở lên |
| Không thấy menu OCL2Cypher | Kiểm tra JAR trong `lib/plugins` của đúng bản USE đang mở, chỉ có một `ocl2cypher-*.jar`, rồi khởi động lại USE |
| Không kết nối được Neo4j | Kiểm tra DBMS đang chạy, cổng Bolt, tên database và tài khoản |
| Docker báo trùng tên container | Container đã tồn tại: dùng `docker start ocl2cypher-neo4j` |
| Docker báo cổng đang dùng | Dùng Neo4j đang chạy, hoặc đổi cổng host và URI tương ứng |
| Nút bị mờ, không bấm được | Làm đúng thứ tự: 1. Connect → 2. Load Graph → chọn invariant → 3. Generate Cypher → 4. Execute Query |
| Load báo lỗi khi có file OCL | Tên invariant trong `.ocl` trùng với `.use`, hoặc dùng lớp/thuộc tính không có trong `.use` |
| Execute báo cần Load Graph | Đã đổi file hoặc kết nối lại; bấm lại **2. Load Graph** |
| Execute báo `GRAPH_ENCODING_MISMATCH` | Graph trong Neo4j được nạp bởi bản plugin cũ; bấm lại **2. Load Graph** (không cần xóa database) |
| Truy vấn dán sang Neo4j Browser báo thiếu tham số | Dùng **Copy Cypher** hoặc **Export Cypher…**, không copy trực tiếp từ *Cypher Editor* |
| Biểu thức OCL bị từ chối | Đọc thông báo trong khung *Status*; plugin chỉ hỗ trợ phần OCL đã được hiện thực |

## 10. Tài liệu tham khảo

Các bài báo và đặc tả liên quan (PDF truy cập mở) nằm trong [`references/`](references),
danh mục đầy đủ kèm nguồn và DOI ở [`references/README.md`](references/README.md):

- **Cypher và ngôn ngữ truy vấn đồ thị**: Cypher (SIGMOD 2018), ngữ nghĩa hình thức của Cypher, openCypher và đại số quan hệ, G-CORE, GQL/SQL-PGQ, PG-Schema.
- **UML/OCL và USE**: đặc tả OCL 2.4, công cụ USE, các vấn đề ngữ nghĩa của OCL.
- **Dịch OCL sang truy vấn cơ sở dữ liệu**: chứng minh tính đúng cho cài đặt SQL của OCL, Mogwaï, kiểm chứng mô hình trên Neo4j.
- **Kiểm chứng hình thức**: phân loại kỹ thuật kiểm chứng phép biến đổi mô hình, *Concrete Semantics with Isabelle/HOL*.
