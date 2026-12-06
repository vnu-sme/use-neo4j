# OCL2Cypher

OCL2Cypher là plugin cho **USE 7.1** (UML-based Specification Environment).
Plugin dịch các invariant OCL của mô hình UML/OCL thành truy vấn **Cypher 5**,
chạy truy vấn đó trên **Neo4j**, rồi đối chiếu kết quả với chính USE.

- Nạp mô hình `.use`, dữ liệu đối tượng `.soil` và (tùy chọn) invariant bổ sung `.ocl`.
- Biến mô hình và dữ liệu thành một property graph rồi ghi vào Neo4j.
- Dịch invariant `context C inv I: …` thành truy vấn Cypher trả về ID các đối tượng vi phạm.
- Chạy truy vấn trên Neo4j, đánh giá cùng invariant bằng USE, so sánh hai tập vi phạm (`PASS` / `MISMATCH`).
- Xem graph, sao chép hoặc xuất truy vấn Cypher và báo cáo.

Các quy tắc dịch được chứng minh đúng bằng Isabelle/HOL trên một tập con OCL;
bản hiện thực Java được đối chiếu bằng kiểm thử và thực nghiệm. Ranh giới giữa hai phần
được mô tả ở [mục 10.5](#105-phạm-vi-chứng-minh-và-hiện-thực).

![Giao diện OCL2Cypher sau khi chạy một invariant](../img/ocl2cypher-workflow.png)

## Mục lục

1. [Cấu trúc repository](#1-cấu-trúc-repository)
2. [Yêu cầu và cài đặt môi trường](#2-yêu-cầu-và-cài-đặt-môi-trường)
3. [Lấy mã nguồn và build](#3-lấy-mã-nguồn-và-build)
4. [Triển khai (deploy)](#4-triển-khai-deploy)
5. [Khởi động Neo4j](#5-khởi-động-neo4j)
6. [Chạy plugin](#6-chạy-plugin)
7. [Demo](#7-demo)
8. [Phạm vi OCL được hỗ trợ](#8-phạm-vi-ocl-được-hỗ-trợ)
9. [Cách graph được lưu trong Neo4j](#9-cách-graph-được-lưu-trong-neo4j)
10. [Tái lập kết quả](#10-tái-lập-kết-quả)
11. [Xử lý lỗi thường gặp](#11-xử-lý-lỗi-thường-gặp)
12. [Tài liệu liên quan](#12-tài-liệu-liên-quan)

## 1. Cấu trúc repository

Module `ocl2cypher` (thư mục chứa README này):

| Đường dẫn | Nội dung |
| --- | --- |
| [`src/main/java`](src/main/java) | Mã nguồn: đọc USE/SOIL, biên dịch OCL → Core → Q → Cypher, thực thi Neo4j, giao diện plugin |
| [`src/main/resources`](src/main/resources) | Khai báo plugin cho USE (`useplugin.xml`); manifest của JAR do `pom.xml` sinh khi đóng gói |
| [`src/test`](src/test) | Kiểm thử và thực nghiệm đối chiếu kết quả |
| [`references`](references) | Bài báo, đặc tả tham khảo (PDF) và [danh mục](references/README.md) |
| [`scripts`](scripts) | Script PowerShell chạy thực nghiệm (mô tả trong [`EXPERIMENT.adoc`](EXPERIMENT.adoc)) |
| [`pom.xml`](pom.xml) | Cấu hình build Maven |
| [`SOURCE-STRUCTURE.md`](SOURCE-STRUCTURE.md) | Mô tả các package, API lập trình và lịch sử thay đổi cấu trúc |
| [`EXPERIMENT.adoc`](EXPERIMENT.adoc) | Quy trình thực nghiệm và định dạng bằng chứng |

Các thư mục liên quan ở cấp repository (thư mục cha):

| Đường dẫn | Nội dung |
| --- | --- |
| `../rtl`, `../use-core`, `../use-gui`, `../use-assembly` | Mã nguồn USE mà plugin build cùng |
| `../example` | Mô hình, snapshot và kết quả mong đợi dùng cho demo và thực nghiệm |
| `../Isabelle-HolIsL` | Chứng minh tính đúng bằng Isabelle/HOL ([README](../Isabelle-HolIsL/README.md)) |

Module phải nằm trong toàn bộ repository vì quá trình build dùng các module USE ở thư mục cha.

## 2. Yêu cầu và cài đặt môi trường

| Thành phần | Phiên bản | Dùng cho |
| --- | --- | --- |
| JDK | **21 trở lên** | Build và chạy USE + plugin |
| Maven | 3.9 trở lên | Build và kiểm thử |
| Git | bất kỳ | Lấy mã nguồn |
| Neo4j | 5.x (đã kiểm thử 5.26) | Chạy truy vấn |
| Docker | bất kỳ | Chỉ khi chạy Neo4j bằng Docker |
| Isabelle | Isabelle2025-2 | Chỉ khi kiểm tra lại chứng minh ([mục 10.4](#104-chứng-minh-hình-thức-isabellehol)) |

Gợi ý cài đặt:

| Hệ điều hành | JDK 21, Maven, Docker |
| --- | --- |
| Windows | Cài JDK 21 (ví dụ Eclipse Temurin), giải nén Maven từ <https://maven.apache.org/download.cgi> và thêm thư mục `bin` vào `PATH`, cài Docker Desktop |
| Ubuntu/Debian | `sudo apt install openjdk-21-jdk docker.io git`; nếu gói `maven` của bản phân phối cũ hơn 3.9 thì tải Maven từ trang chủ |
| Arch Linux | `sudo pacman -S jdk21-openjdk maven docker git` |
| macOS (Homebrew) | `brew install openjdk@21 maven git`, cài Docker Desktop |

Lần build và lần chạy kiểm thử đầu tiên cần Internet để Maven tải thư viện và plugin.

Kiểm tra phiên bản (PowerShell hoặc bash):

```bash
java -version
javac -version
mvn -version
```

Cả `java`, `javac` và JDK mà Maven dùng (dòng `Java version` của `mvn -version`) đều phải từ phiên bản 21.

## 3. Lấy mã nguồn và build

```bash
git clone https://github.com/vnu-sme/use-neo4j.git
cd use-neo4j
git checkout ocl2cypher
cd ocl2cypher
```

Mọi lệnh bên dưới chạy từ thư mục `ocl2cypher`. Chọn **một** trong hai cách build sau.

**Cách 1 — Build đầy đủ, kèm plugin RTL.** Module `rtl` phụ thuộc `use-validator`, mà `use-validator` cần
thư viện `kodkod:kodkod:1.0`. Thư viện này không có trên Maven Central; repository kèm sẵn file JAR ở
`../validator/lib/kodkod.jar`. Cài file này vào kho Maven cục bộ (chỉ cần làm một lần trên mỗi máy), rồi build:

```bash
# bash (Linux/macOS)
mvn install:install-file -Dfile=../validator/lib/kodkod.jar -DgroupId=kodkod -DartifactId=kodkod -Dversion=1.0 -Dpackaging=jar
mvn -f ../pom.xml -pl rtl,use-core,use-gui,ocl2cypher,use-assembly -am -Dmaven.test.skip=true install
```

```powershell
# PowerShell (Windows)
mvn install:install-file "-Dfile=..\validator\lib\kodkod.jar" "-DgroupId=kodkod" "-DartifactId=kodkod" "-Dversion=1.0" "-Dpackaging=jar"
mvn -f ..\pom.xml -pl rtl,use-core,use-gui,ocl2cypher,use-assembly -am "-Dmaven.test.skip=true" install
```

Kết quả phải là `BUILD SUCCESS` cho các module `use`, `use-core`, `use-gui`, `use-validator`, `rtl`,
`OCL2Cypher`, `use-assembly`. Lần đầu `use-validator` mất vài phút để tải thư viện; khi đã có thư viện
trong `~/.m2`, lệnh chạy khoảng nửa phút.

**Cách 2 — Build không cần kodkod.** OCL2Cypher chỉ phụ thuộc `use-core` và `use-gui`, nên có thể bỏ `rtl`
khỏi danh sách module. Khi đó Maven không build `use-validator` và không cần `kodkod`. Gói USE tạo ra vẫn có
OCL2Cypher, chỉ thiếu plugin RTL (`lib/plugins/rtl-*.jar`):

```bash
# bash (Linux/macOS)
mvn -f ../pom.xml -pl use-core,use-gui,ocl2cypher,use-assembly -am -Dmaven.test.skip=true install
```

```powershell
# PowerShell (Windows)
mvn -f ..\pom.xml -pl use-core,use-gui,ocl2cypher,use-assembly -am "-Dmaven.test.skip=true" install
```

Kết quả phải là `BUILD SUCCESS` cho các module `use`, `use-core`, `use-gui`, `OCL2Cypher`, `use-assembly`.

Cả hai cách đều tạo ra:

```text
target/ocl2cypher-7.1.0.jar              plugin
../use-assembly/target/use-7.1.0.zip     USE kèm plugin (Windows)
../use-assembly/target/use-7.1.0.tar.gz  USE kèm plugin (Linux/macOS)
```

Lệnh trên bỏ qua kiểm thử để build nhanh; kiểm thử chạy riêng ở [mục 10](#10-tái-lập-kết-quả).
Lệnh `install` đồng thời đưa các module USE vào `~/.m2`, nhờ đó có thể chạy kiểm thử trực tiếp trong thư mục `ocl2cypher`.

Khi chỉ sửa plugin và đã có bản USE tương thích, build lại riêng plugin:

```bash
mvn -f ../pom.xml -pl ocl2cypher -am -Dmaven.test.skip=true install
```

## 4. Triển khai (deploy)

### 4.1. Chạy USE kèm plugin trên máy build

Linux/macOS:

```bash
mkdir -p ../use-assembly/target/unpacked
tar -xzf ../use-assembly/target/use-7.1.0.tar.gz -C ../use-assembly/target/unpacked
../use-assembly/target/unpacked/use-7.1.0/bin/use
```

Windows (PowerShell):

```powershell
Expand-Archive -LiteralPath ..\use-assembly\target\use-7.1.0.zip -DestinationPath ..\use-assembly\target\unpacked
..\use-assembly\target\unpacked\use-7.1.0\bin\use.bat
```

Script khởi động gọi `java` trong `PATH`, nên `java` phải là JDK/JRE 21 trở lên.
Plugin đã được đóng gói sẵn tại `use-7.1.0/lib/plugins/ocl2cypher-7.1.0.jar`.
Dòng chào của USE hiển thị `USE version 7.1.1`; đó là phiên bản nội bộ của USE, còn artifact Maven mang số 7.1.0.
Khi triển khai một bản build mới, giải nén vào thư mục mới để không lẫn với bản cũ.

### 4.2. Cập nhật plugin cho một bản USE có sẵn

1. Đóng USE.
2. Chép `target/ocl2cypher-7.1.0.jar` vào thư mục `lib/plugins` của bản USE đó.
3. Chỉ giữ **một** file `ocl2cypher-*.jar` trong `lib/plugins`.
4. Mở lại USE.

### 4.3. Triển khai sang máy khác

1. Chép `use-7.1.0.zip` (Windows) hoặc `use-7.1.0.tar.gz` (Linux/macOS) sang máy đích và giải nén.
2. Cài JDK/JRE 21 trở lên (máy đích không cần Maven).
3. Chạy `bin/use.bat` (Windows) hoặc `bin/use` (Linux/macOS).
4. Chép kèm các file `.use`, `.soil`, `.ocl` cần dùng, ví dụ từ `../example`.

## 5. Khởi động Neo4j

### Cách 1: Docker

bash (Linux/macOS):

```bash
docker volume create ocl2cypher-data
docker run --name ocl2cypher-neo4j -d \
  -p 127.0.0.1:7474:7474 -p 127.0.0.1:7687:7687 \
  -e NEO4J_AUTH=neo4j/ocl2cypher-demo-2026 \
  -v ocl2cypher-data:/data neo4j:5.26
docker logs -f ocl2cypher-neo4j     # đợi dòng "Started.", rồi Ctrl+C
```

PowerShell (Windows):

```powershell
docker volume create ocl2cypher-data
docker run --name ocl2cypher-neo4j -d `
  -p 127.0.0.1:7474:7474 -p 127.0.0.1:7687:7687 `
  -e NEO4J_AUTH=neo4j/ocl2cypher-demo-2026 `
  -v ocl2cypher-data:/data neo4j:5.26
docker logs ocl2cypher-neo4j
```

Khi log có dòng `Started.`, mở <http://localhost:7474> và chạy thử `RETURN 1 AS ok;`.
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
| --- | --- | --- |
| **1. Connect** | Nhập URI, Database, User, Password ở khung *Neo4j Connection*, bấm **1. Connect** | Hiện `Connected: <database>`; nút đổi thành **Disconnect**. Kết nối chạy nền nên cửa sổ không bị treo |
| **2. Load Graph** | Ở khung *Input Files*, chọn **USE File** (`.use`) và **SOIL File** (`.soil`) bằng **Browse**; **OCL File** để trống hoặc chọn `.ocl`. Bấm **2. Load Graph** | Graph được ghi vào Neo4j; *Graph View* hiện các lớp; *Invariants* liệt kê các invariant |
| Chọn invariant | Bấm nút radio của invariant cần kiểm tra (invariant đầu tiên được chọn sẵn) | Cypher và kết quả cũ (nếu có) được xóa |
| **3. Generate Cypher** | Bấm **3. Generate Cypher** | OCL được kiểm tra kiểu và dịch; truy vấn hiện trong *Cypher Editor* |
| **4. Execute Query** | Bấm **4. Execute Query** | Truy vấn chạy trên Neo4j, USE đánh giá cùng invariant, hai kết quả được so sánh |

Invariant được xác định theo `Context::Name`. Khi hai lớp có invariant cùng tên
(ví dụ `Family::Named` và `FamilyMember::Named` trong demo Families), danh sách hiển thị tên đầy đủ `Context::Name`.

Kết quả nằm ở khung *Result*:

- Tab **Text / JSON**: danh sách vi phạm, dòng `USE ↔ Neo4j comparison`, tập vi phạm của từng bên, thời gian chạy và truy vấn.
- Tab **Query Results**: bảng ID các đối tượng vi phạm, có ô lọc.

| Kết quả so sánh | Ý nghĩa |
| --- | --- |
| `PASS` | USE và Neo4j trả về **cùng** tập đối tượng vi phạm (tập đó có thể khác rỗng) |
| `MISMATCH` | Hai tập khác nhau; báo cáo liệt kê phần chỉ có ở mỗi bên |
| `UNAVAILABLE` | Không đánh giá được phía USE; xem thông báo kèm theo |

Tập vi phạm rỗng nghĩa là không đối tượng nào vi phạm invariant đang kiểm tra.

Phải bấm lại **2. Load Graph** khi đổi file USE/SOIL/OCL, hoặc sau khi Disconnect rồi Connect lại.

### 6.2. File OCL tùy chọn

File `.ocl` chỉ dùng để **thêm** invariant. Nội dung của nó được nối vào cuối file `.use`
dưới một mục `constraints`; các invariant trong `.use` vẫn được giữ. File chỉ nên chứa
các khai báo `context <Lớp> inv <Tên>: <biểu thức>`, dùng các lớp và thuộc tính đã có
trong `.use`. Tên invariant không được trùng với invariant sẵn có **của cùng lớp ngữ cảnh**
(nếu trùng, bước Load báo lỗi của USE). Cú pháp phải hợp lệ với parser của USE,
ví dụ phép chia lấy dư viết `x.mod(3)`, còn `x div 3` viết dạng trung tố.

### 6.3. Các nút khác

| Nút | Chức năng |
| --- | --- |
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

Đường dẫn tính từ thư mục `ocl2cypher` (trên Windows dùng `\` thay cho `/`):

| Trường | File |
| --- | --- |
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
Ví dụ có qualifier và association class: `../example/advanced-adapters/advanced.use` với `advanced.soil`.

## 8. Phạm vi OCL được hỗ trợ

Bảng dưới đây được đối chiếu bằng cách biên dịch thử từng cấu trúc trên công cụ.
Biểu thức nằm ngoài phạm vi bị từ chối kèm mã lỗi; công cụ không sinh truy vấn gần đúng.

### 8.1. Được hỗ trợ

| Nhóm | Cấu trúc |
| --- | --- |
| Kiểu | `Boolean`, `Integer`, `Real`, `String`, lớp, `Set(T)`, `Bag(T)` |
| Hằng | `true`/`false`, số nguyên, số thực biểu diễn chính xác ở binary64 (ví dụ `0.5`, `1.75`), chuỗi `'…'`, `Set{…}`, `Bag{…}` |
| Logic ba trị | `not`, `and`, `or`, `xor`, `implies`, `oclIsUndefined()` |
| So sánh | `=`, `<>` cho mọi kiểu nguyên tử và đối tượng; `<`, `<=`, `>`, `>=` cho `Integer`/`Real` |
| Số học | `+`, `-`, `*`, đổi dấu, `/` (Real), `div`, `.mod(n)`, `abs()`, `max()`, `min()`, trộn `Integer` với `Real`; `floor()`, `round()` (xem 8.3) |
| Collection | `->size()`, `->isEmpty()`, `->notEmpty()`, `->count(x)`, `->includes(x)`, `->excludes(x)`, `->includesAll(c)`, `->excludesAll(c)`, `->union(c)`, `->intersection(c)`, `->sum()` (xem 8.3) |
| Iterator (đúng một biến lặp) | `select`, `reject`, `collect`, `exists`, `forAll`, `isUnique` |
| Navigation | Theo tên vai trò, tới một hoặc nhiều đối tượng (`Set`/`Bag`); có qualifier `self.role['k']`; tới đối tượng association class (`self.loan`); qua đầu `ordered` (thứ tự được bỏ qua) |
| Kiểu đối tượng | `C.allInstances()`, `oclIsTypeOf(T)`, `oclIsKindOf(T)`, `oclAsType(T)` |
| Cấu trúc khác | `let x : T = e in …`, `if … then … else … endif` |

### 8.2. Không được hỗ trợ

| Cấu trúc | Mã lỗi khi gặp |
| --- | --- |
| Phép trên `String` ngoài `=`/`<>`: so sánh thứ tự, `concat`, `size`, `toUpper`… | `E_TYPE`, `E_RESOLUTION` |
| Iterator `any`, `one`, `iterate`, `sortedBy`, `closure`…; iterator nhiều biến | `E_RESOLUTION` |
| Chuyển đổi collection (`asSet`, `asBag`…), `Sequence`, `OrderedSet`, `Tuple`, `oclUndefined(T)` | `E_RESOLUTION` |
| So sánh bằng trên kết quả navigation qua đầu `ordered` | `E_UNSUPPORTED_ORDERED_EQUALITY` |
| Hằng `Real` không biểu diễn chính xác ở binary64 (ví dụ `0.1`) | `R-REAL-EXACT-UNSUPPORTED` |
| Phép số học mà công cụ không chứng nhận được nằm trong INT64 (xem 8.3) | `R_NUMERIC_CAPABILITY` |

Ràng buộc ở mức mô hình (bước Load báo `E_USE_SOIL_INPUT`): mô hình phải có ít nhất một lớp; chỉ hỗ trợ
association nhị phân, không derived/union/subset/redefined, không bội số rời rạc, không có đúng một đầu
`ordered`; không thuộc tính derived; thuộc tính chỉ có kiểu nguyên tử hoặc tham chiếu đối tượng (không
collection, enumeration hay kiểu dữ liệu USE); không operation, pre/postcondition, protocol state machine;
invariant phải có ngữ cảnh là lớp, không phải invariant tồn tại và không khai báo biến ngữ cảnh tường minh
(`context p : Person inv …`).

### 8.3. Điều kiện số học

Neo4j tính số nguyên trên INT64 và số thực trên binary64, trong khi OCL dùng số học toán học.
Công cụ chỉ sinh truy vấn khi **chứng nhận** được rằng mọi giá trị trung gian nằm trong phạm vi
biểu diễn chính xác, dựa trên hằng số và miền giá trị thực tế của thuộc tính trong snapshot.
Khi không chứng nhận được, invariant bị từ chối thay vì cho kết quả có thể sai. Hệ quả thường gặp:

- `self.age + 1 > 0` được chấp nhận vì miền của `age` lấy từ snapshot;
- phép số học trên kết quả `->size()`/`->count()` (ví dụ cộng hai kích thước) bị từ chối vì kích thước có thể lớn tới INT64_MAX;
- `->sum()` trên collection lấy từ dữ liệu thường bị từ chối; trên hằng như `Set{2, 2, -1}->sum()` được chấp nhận;
- `floor()`/`round()` được chấp nhận với đối số hằng (ví dụ `(-1.2).floor()`), có thể bị từ chối khi đối số là thuộc tính.

Mã lỗi bắt đầu bằng `E_` đến từ bước phân tích và kiểu, `N_` từ bước hạ xuống Core, `R_`/`R-` từ bước
sinh Cypher, `G_`/`MM_` từ bước dựng graph, `E_USE_SOIL_INPUT` từ bước đọc file.

## 9. Cách graph được lưu trong Neo4j

Mỗi mô hình nằm trong một namespace riêng, xác định bởi thuộc tính `modelKey` (tên `model` trong file `.use`).
Mọi node do plugin tạo mang thêm nhãn `OCL2CypherManaged`; plugin chỉ thay thế các node đó và báo
`MODEL_NAMESPACE_NOT_OWNED` nếu namespace chứa dữ liệu khác.

| Node (nhãn) | Biểu diễn |
| --- | --- |
| `Model` | Gốc của namespace; lưu phiên bản mã hoá (`encodingProfile = ocl2cypher-canonical`, `encodingVersion = 7.5`) |
| `UmlClass` | Một lớp; thuộc tính `classKey` |
| `Attribute` | Khai báo thuộc tính; `attributeKey = Lớp::tên` |
| `Object` (+ nhãn tên lớp; + `AssociationClassObject` nếu là đối tượng association class) | Một đối tượng; `use_id` là tên đối tượng trong USE |
| `AttributeValue` | Giá trị một thuộc tính của một đối tượng: `valueState` (`DEFINED`/`BOTTOM`), `valueType`, `codecId`, `value` |

| Quan hệ | Ý nghĩa |
| --- | --- |
| `Extends` | Kế thừa giữa hai `UmlClass` |
| `HasAttribute` | `UmlClass` → `Attribute` |
| `AssociateWith` / `Aggregates` / `ComposeOf` | Khai báo association (thường / aggregation / composition) giữa hai lớp |
| `InstanceOf` | `Object` → lớp trực tiếp của nó; `AttributeValue` → `Attribute` |
| `ObjectHasAttribute` | `Object` → `AttributeValue` |
| `LinkAssociateWith` / `LinkAggregates` / `LinkComposeOf` | Một link giữa hai đối tượng; mang `associationKey`, `sourceRole`, `targetRole` và giá trị qualifier |
| `AssociationClassSourceParticipant` / `AssociationClassTargetParticipant` | Đối tượng association class → hai đối tượng tham gia |

Giá trị không xác định của OCL được lưu tường minh (`valueState = BOTTOM`), không dùng `null` của Neo4j.
Graph được ghi trong một transaction: lớp và lược đồ trước, đối tượng sau, kiểm tra số node/quan hệ trước khi commit.
Nếu graph giống hệt đã có (cùng fingerprint), plugin dùng lại mà không ghi lại.

## 10. Tái lập kết quả

### 10.1. Bộ kiểm thử

Sau khi build ở mục 3, từ thư mục `ocl2cypher`:

```bash
mvn test
```

Kết quả mong đợi khi **không** có Neo4j: `BUILD SUCCESS`, `Tests run: 494, Failures: 0, Errors: 0, Skipped: 13`
(khoảng 15 giây). Trong đó 7 test case study dùng fixture `../research/Case Study` không có trên nhánh này
nên được bỏ qua; số còn lại là các test cần Neo4j.

Để chạy cả các test trên Neo4j thật, dùng một database dành riêng cho thử nghiệm (ví dụ container ở mục 5):

```bash
export NEO4J_URI=bolt://localhost:7687 NEO4J_DB=neo4j NEO4J_USER=neo4j NEO4J_PASSWORD=ocl2cypher-demo-2026
export OCL2CYPHER_RUN_NEO4J_E2E=true OCL2CYPHER_RUN_CARRENTAL_E2E=true OCL2CYPHER_RUN_MEDICAL_E2E=true
mvn test
```

```powershell
$env:NEO4J_URI = 'bolt://localhost:7687'; $env:NEO4J_DB = 'neo4j'
$env:NEO4J_USER = 'neo4j'; $env:NEO4J_PASSWORD = 'ocl2cypher-demo-2026'
$env:OCL2CYPHER_RUN_NEO4J_E2E = 'true'; $env:OCL2CYPHER_RUN_CARRENTAL_E2E = 'true'; $env:OCL2CYPHER_RUN_MEDICAL_E2E = 'true'
mvn test
```

Kết quả mong đợi: `Tests run: 585, Failures: 0, Errors: 0, Skipped: 7`. Mỗi test ghi vào một namespace
`ocl2cypher-e2e-…` riêng và xóa namespace đó khi xong; đặt `OCL2CYPHER_KEEP_E2E_GRAPHS=true` để giữ lại kiểm tra.

### 10.2. Thực nghiệm trên corpus ví dụ

Chạy trên toàn bộ snapshot trong `../example` (không cần Neo4j hay giao diện):

```bash
OCL2CYPHER_EXPERIMENT_LIVE=false mvn -Dtest=ExampleCorpusExperimentIT -Docl2cypher.allSnapshots=true test
```

```powershell
$env:OCL2CYPHER_EXPERIMENT_LIVE = 'false'
mvn "-Dtest=ExampleCorpusExperimentIT" "-Docl2cypher.allSnapshots=true" test
```

Kết quả mong đợi: `BUILD SUCCESS`, và trong `target/experiments/<runId>/summary.json`:

| Trường | Giá trị |
| --- | --- |
| `subjects` | 35 |
| `localUseCoreQComparisonsPassed` | 564 (mọi phép so sánh USE–Core–Q đều khớp) |
| `generatedQueries` | 564 |
| `expectedInvariantRejectionsPassed` / `boundaryRejectionsPassed` | 24 / 27 (các trường hợp phải bị từ chối đều bị từ chối) |
| `failureCount` | 0 |
| `status` | `PASS` |

Để so sánh thêm với Neo4j thật, đặt các biến `NEO4J_*` như ở 10.1 và `OCL2CYPHER_EXPERIMENT_LIVE=true`;
khi đó `liveUseNeo4jComparisonsPassed` cũng phải bằng 564. Runner dùng namespace thử nghiệm riêng và tự dọn sau khi chạy.
Báo cáo nằm dưới `target/experiments/<runId>/`: `summary.json`, các file CSV, truy vấn `.cypher` và tập ID `.ids.tsv`.
Có thể chọn thư mục bằng `-Docl2cypher.experimentOutput=<thư mục>`.

### 10.3. Thực nghiệm khả năng mở rộng

Sinh snapshot cỡ tăng dần, nạp vào Neo4j, chạy truy vấn và so với USE (cần Neo4j):

```bash
export NEO4J_URI=bolt://localhost:7687 NEO4J_DB=neo4j NEO4J_USER=neo4j NEO4J_PASSWORD=ocl2cypher-demo-2026
OCL2CYPHER_SCALE_LIVE=true mvn -Dtest=ScalabilityExperimentIT \
  -Docl2cypher.scaleSizes=50,200,500 -Docl2cypher.scaleWarmups=3 -Docl2cypher.scaleRepetitions=10 test
```

Kết quả nằm ở `target/experiments/<runId>/scale/` (`scale-summary.json`, `phase-timings.csv`, `query-samples.csv`, truy vấn).
Thời gian đo phụ thuộc máy; tham số, script PowerShell tương ứng và cách đọc kết quả ở [`EXPERIMENT.adoc`](EXPERIMENT.adoc).

### 10.4. Chứng minh hình thức (Isabelle/HOL)

Hướng dẫn cài Isabelle, kiểm tra toàn bộ chứng minh và bản đồ các lý thuyết nằm ở
[`../Isabelle-HolIsL/README.md`](../Isabelle-HolIsL/README.md). Lệnh ngắn gọn, chạy từ thư mục `../Isabelle-HolIsL`:

```bash
isabelle build -v -d isabelle_stage1 UML_OCL_Graph_Verification
```

Thành công khi lệnh kết thúc với mã 0 và log có `Finished UML_OCL_Graph_Verification`.
Định lý cuối cùng nằm trong `isabelle_stage1/OclCypherCorrectness.thy`:

| Định lý | Nội dung |
| --- | --- |
| `ocl_cypher_expr_correct` | Với mọi biểu thức OCL đúng kiểu, đánh giá biểu thức Cypher sinh ra trên graph bằng đánh giá biểu thức OCL gốc trên snapshot |
| `ocl_cypher_correct` | Với snapshot hợp lệ và invariant biên dịch được: graph sinh ra hợp lệ, đối tượng ↔ node là song ánh, mọi đối tượng nhận cùng giá trị ở hai phía, và tập ID truy vấn Cypher trả về **bằng** tập vi phạm OCL |

Trên Windows có thể gọi Isabelle qua Cygwin đi kèm (đổi đường dẫn cài đặt theo máy):

```powershell
$env:HOME = '/tmp'
& 'G:\Tools\Isabelle2025-2\contrib\cygwin\bin\bash.exe' --login -c `
  "/cygdrive/g/Tools/Isabelle2025-2/bin/isabelle build -v -d <đường-dẫn-cygwin-tới>/Isabelle-HolIsL/isabelle_stage1 UML_OCL_Graph_Verification"
```

### 10.5. Phạm vi chứng minh và hiện thực

| Phần | Cách đảm bảo |
| --- | --- |
| Quy tắc dịch trên tập con OCL được hình thức hoá: hằng, `self`, biến, `let`, `if`, thuộc tính, navigation không qualifier, `allInstances`, `not`/`-`/`oclIsUndefined`/`size`/`isEmpty`/`notEmpty`/`sum`, các phép logic, so sánh, `count`/`includes`/`excludes`, `+ - *`, `div`/`mod`, `select`/`reject`/`collect`/`forAll`/`exists` | Chứng minh bằng Isabelle/HOL (mục 10.4), trên cây cú pháp Cypher rút gọn và số học toán học |
| Cấu trúc chỉ có trong công cụ: qualifier, association class, `oclIsTypeOf`/`oclIsKindOf`/`oclAsType`, chuyển `Integer` sang `Real`, `/`, `abs`/`floor`/`round`/`max`/`min`, `includesAll`/`excludesAll`, `union`/`intersection`, `isUnique`, hằng `Set{}`/`Bag{}` | Kiểm thử đối chiếu với bộ đánh giá Core/Q độc lập và với USE (mục 10.1–10.2) |
| Bản hiện thực Java (viết tay theo cùng quy tắc, không sinh từ Isabelle), biểu diễn giá trị gắn nhãn trong Cypher, chứng nhận phạm vi số học, in truy vấn thành văn bản, thực thi trên Neo4j | Kiểm thử, kiểm tra cú pháp bằng parser Cypher của Neo4j, và so sánh tập vi phạm USE ↔ Neo4j trên corpus (mục 10.1–10.3) |

## 11. Xử lý lỗi thường gặp

| Hiện tượng | Cách xử lý |
| --- | --- |
| Build báo sai phiên bản Java | Kiểm tra `java`, `javac`, `mvn -version` đều dùng JDK 21 trở lên |
| Build dừng ở `use-validator`: `Could not find artifact kodkod:kodkod:jar:1.0` | Cài `../validator/lib/kodkod.jar` vào `~/.m2` (Cách 1, mục 3), hoặc build theo Cách 2 không có `rtl`. Nếu vẫn lỗi sau khi cài, xóa các file `*.lastUpdated` trong `~/.m2/repository/kodkod/kodkod/1.0/` |
| `mvn test` lần đầu báo không tải được `surefire-junit-platform` | Lần chạy đầu cần Internet; bỏ cờ offline `-o` nếu có |
| `bin/use: Permission denied` (bản USE giải nén từ gói cũ) | `chmod +x bin/use`, hoặc chạy `sh bin/use` |
| Không thấy menu OCL2Cypher | Kiểm tra JAR trong `lib/plugins` của đúng bản USE đang mở, chỉ có một `ocl2cypher-*.jar`, rồi khởi động lại USE |
| Không kết nối được Neo4j | Kiểm tra DBMS đang chạy, cổng Bolt, tên database và tài khoản |
| Docker báo trùng tên container | Container đã tồn tại: dùng `docker start ocl2cypher-neo4j` |
| Docker báo cổng đang dùng | Dùng Neo4j đang chạy, hoặc đổi cổng host và URI tương ứng |
| Nút bị mờ, không bấm được | Làm đúng thứ tự: 1. Connect → 2. Load Graph → chọn invariant → 3. Generate Cypher → 4. Execute Query |
| Load báo `E_USE_SOIL_INPUT` | File dùng cấu trúc ngoài phạm vi (mục 8.2), tên invariant trong `.ocl` trùng với `.use`, hoặc dùng lớp/thuộc tính không có trong `.use` |
| Execute báo cần Load Graph | Đã đổi file hoặc kết nối lại; bấm lại **2. Load Graph** |
| Execute báo `GRAPH_ENCODING_MISMATCH` | Graph trong Neo4j được nạp bởi bản plugin cũ; bấm lại **2. Load Graph** (không cần xóa database) |
| Truy vấn dán sang Neo4j Browser báo thiếu tham số | Dùng **Copy Cypher** hoặc **Export Cypher…**, không copy trực tiếp từ *Cypher Editor* |
| Generate báo `E_…`, `N_…` | Biểu thức OCL ngoài phạm vi; xem mục 8 và thông báo trong khung *Status* |
| Generate báo `R_NUMERIC_CAPABILITY` hoặc `R-REAL-EXACT-UNSUPPORTED` | Không chứng nhận được phạm vi số học; xem mục 8.3 |

## 12. Tài liệu liên quan

- [`SOURCE-STRUCTURE.md`](SOURCE-STRUCTURE.md): kiến trúc mã nguồn và API lập trình (`UseSoilInput.load`, `ModelInputCompiler.compile`).
- [`EXPERIMENT.adoc`](EXPERIMENT.adoc): quy trình thực nghiệm, script PowerShell và định dạng bằng chứng.
- [`../Isabelle-HolIsL/README.md`](../Isabelle-HolIsL/README.md): chứng minh hình thức.
- [`references/`](references) và [`references/README.md`](references/README.md): bài báo và đặc tả (PDF truy cập mở), gồm
  Cypher (SIGMOD 2018), ngữ nghĩa hình thức của Cypher, openCypher và đại số quan hệ, G-CORE, GQL/SQL-PGQ, PG-Schema;
  đặc tả OCL 2.4, công cụ USE, các vấn đề ngữ nghĩa của OCL; chứng minh tính đúng cho cài đặt SQL của OCL, Mogwaï,
  kiểm chứng mô hình trên Neo4j; phân loại kỹ thuật kiểm chứng phép biến đổi mô hình, *Concrete Semantics with Isabelle/HOL*.
