# OCL → Cypher: đặc tả hình thức và chứng minh đúng đắn (stage 2)

Isabelle2025-2. Hai session:

```
isabelle build -d . OCL_Cypher_Foundations   # ~4 phút
isabelle build -d . OCL_Cypher_Formal        # ~1,5 phút
```

Không có `sorry`/`oops`; build thường (không cần `quick_and_dirty`).

## Các thành phần

| Theory | Nội dung |
|---|---|
| `foundations/Base` | chia nguyên cắt về 0 (`div_trunc`, `mod_trunc`, như Java/Neo4j/USE), so sánh chuỗi từ điển, `mmap_opt`/`mbind_opt` trên multiset |
| `foundations/ClassModel` | **class diagram**: lớp, kế thừa bội, thuộc tính nguyên thủy `[0..1]`/`[1..1]`, kết hợp hai ngôi có bội số; `model_wf` |
| `foundations/ObjectModel` | **object diagram** (trạng thái hệ thống): đối tượng, slot, link (`ostate`); `state_conforms` (đúng kiểu, thuộc tính bắt buộc, bội số; các link là một tập như trong USE) |
| `foundations/OclSyntax` | cú pháp trừu tượng OCL theo metamodel OMG: tham chiếu đã phân giải (`OAttr e (owner,name)`, `ONav e A dir`, `BEq EqVal/EqSet/EqBag`, `let` có kiểu); hệ kiểu `typeof`, `inv_wf` |
| `foundations/OclSemantics` | ngữ nghĩa OCL (profile USE) **trực tiếp trên mô hình đối tượng**: `oeval M σ self ρ e`; undefined = undefined, logic Kleene, `forAll/exists` coi undefined là false, `includes/excludes/count` trên undefined cho `false/false/0`, navigation to-many cho Set; định lý an toàn kiểu `oeval_ty` |
| `foundations/PropertyGraph` | đồ thị thuộc tính kiểu Neo4j |
| `CypherSyntax` | cú pháp trừu tượng một lõi Cypher chỉ đọc: biểu thức (null, CASE, list comprehension, `all/any/none`, `reduce`, pattern comprehension, …), mệnh đề `[OPTIONAL] MATCH … WHERE`, `WITH [DISTINCT] … (count/collect/count(*)) WHERE`, `UNWIND`, `RETURN [DISTINCT]` |
| `CypherSemantics` | ngữ nghĩa **riêng của Cypher** (Francis et al., SIGMOD 2018; Neo4j 5): giá trị có `null`, so sánh/số học lan truyền null, `=` trên list theo Kleene, `IN`, CASE lười, `%` trên số thực, `r:T`; mệnh đề là hàm bảng → bảng (multiset bản ghi), khớp mẫu đẳng cấu quan hệ, kiểm tra kiểu biến mẫu, OPTIONAL MATCH, gom nhóm/aggregation (kể cả bảng rỗng), DISTINCT; **miền số** tham số hoá (`exact_dom`, `neo4j_dom` = int 64-bit + double); **phân tích ngữ nghĩa tĩnh** `query_wf` (biến chưa khai báo, cột trùng tên, UNWIND trùng biến, biến vừa node vừa quan hệ, …). Ngữ nghĩa **phi tất định**: mỗi biểu thức/mệnh đề trả về *tập* kết quả (`'a outcomes = 'a option set`); `collect` và pattern comprehension cho mọi thứ tự, độc lập ở từng chỗ (`perms`), các bag được xử lý theo từng phần tử với lựa chọn độc lập (`choices`, `mmapS`, `mbindS`, `filterS`) |
| `CypherRefinement` | mọi miền số tinh chỉnh ngữ nghĩa chính xác: `Some T ∈ run_query_in D G q ⟹ Some T ∈ run_query G q` |
| `GraphEncoding` | đặc tả biểu diễn `rep_spec` và quan hệ `represents Σ M σ γ G` (R1–R4) cho **mọi** đồ thị; cách xây `build` và định lý `build_represents` |
| `Translation` | các luật dịch `tr` và truy vấn kiểm tra `violation_query`/`compile` (bảng luật ở đầu file) |
| `Simulation` | tương ứng giá trị `vrel` (undefined↔null, đối tượng↔node, Set/Bag↔*mọi* list liệt kê multiset), môi trường `env_ok`; `allv A P` (mọi kết quả trong `A` là giá trị thỏa `P`, không lỗi) |
| `OperatorRules` | đúng đắn từng luật: một ngôi, hai ngôi (kể cả `=` Set/Bag, div/mod, includes/excludes/count), iterator |
| `NavigationRule` | đúng đắn luật thuộc tính và navigation (to-one/to-many) trên mọi đồ thị thỏa `represents` |
| `QueryWellFormed` | truy vấn sinh ra qua được phân tích ngữ nghĩa của Neo4j: `violation_query_wf` |
| `Correctness` | **`tr_correct`**: với mọi biểu thức OCL có kiểu, *mọi* kết quả của `tr Σ M e` theo ngữ nghĩa Cypher là giá trị (không lỗi) tương ứng với `oeval` |
| `QueryCorrectness` | **`query_correct`**: `run_query G (violation_query Σ M I) = {Some (mset_set ((λob. [violation ↦ CStr ob]) ` violations M σ I))}`; hệ quả `compile_correct`, `compile_build_correct` |
| `Examples` | mô hình Person/Parenthood/Marriage, 4 invariant, kiểm tra bằng `eval`; `export_code … in Scala` |

## Định lý chính

```
theorem query_correct:
  assumes "model_wf M" "state_conforms M σ" "represents Σ M σ γ G" "inv_wf M I"
  shows "run_query G (violation_query Σ M I) =
         {Some (mset_set ((λob. [violation_col ↦ CStr ob]) ` violations M σ I))}"
```

Vế phải là tập *một* phần tử: dù Cypher chọn thứ tự nào cho các list sinh từ
bag (ở mỗi `collect`, mỗi pattern comprehension, độc lập với nhau), truy vấn
luôn trả đúng một bảng, và bảng đó là tập vi phạm.

`violations` được định nghĩa chỉ bằng ngữ nghĩa OCL trên object diagram;
`run_query` chỉ bằng ngữ nghĩa Cypher trên đồ thị. Không có giả thiết nào nhắc
tới cách dịch ngoài `represents` (R1–R4).

Với số của Neo4j (số nguyên 64-bit, double):

```
corollary neo4j_query_sound:
  assumes "model_wf M" "state_conforms M σ" "represents Σ M σ γ G"
      and "compile Σ M I = Some q"
  shows "run_query_neo4j G q ⊆ {None, Some (mset_set ((λob. [violation_col ↦ CStr ob]) ` violations M σ I))}"
```

tức là mọi lần chạy truy vấn hoặc lỗi (tràn số, kết quả thực không biểu diễn được bằng
double) hoặc trả đúng tập vi phạm; không bao giờ trả kết quả sai.

### Nguyên tắc của ngữ nghĩa Cypher

`None` gộp mọi trường hợp mà ngữ nghĩa không khẳng định gì: lỗi lúc chạy,
truy vấn bị Neo4j từ chối khi phân tích tĩnh, và các trường hợp fragment
không đặc tả. Ngữ nghĩa chỉ chứa `Some v` khi Neo4j 5 có thể trả `v`.

Tập kết quả không bao giờ rỗng (`ceval_in_ne`, `run_query_in_ne`), nên
`allv A (λx. x = v)` cùng `A ≠ {}` cho `A = {Some v}` (`allv_eq_single`).
Ví dụ `cypher_collect_any_order`: hai `collect(x)` trên cùng một bảng có thể
cho `[1,2]` và `[2,1]` trong cùng một dòng.

## Kiểm thử trên Neo4j (`tests/`)

Chứng minh chỉ nói về ngữ nghĩa Cypher *trong Isabelle*; việc ngữ nghĩa này
khớp với engine Neo4j thì chỉ kiểm thử được. Session `OCL_Cypher_Tests`
(không thuộc phần đã chứng minh) xuất ra `tests/part_*.json`:

* `UnitTests`: 97 biểu thức, kết quả mong đợi được chứng minh từ `ceval_in`
  (`unit_tests_hold`);
* `TestModel`/`States`: mô hình có lớp trừu tượng, đa kế thừa, thuộc tính Real,
  hai cách mã hoá (Σ1, Σ2: quan hệ lưu ngược chiều), 37 invariant phủ mọi luật
  dịch, 24 trạng thái ngẫu nhiên (`gen_states.py`) thỏa `state_conforms`;
* `Dump`: truy vấn từ `compile`, đồ thị từ `build`, vi phạm từ `violations_list`;
  `Printer` (chỉ dùng cho kiểm thử) in AST ra chuỗi Cypher.

```
isabelle build -d . -d tests OCL_Cypher_Tests      # ~1 phút
NEO4J_PASSWORD=... python tests/run_neo4j.py      # Cypher 5 và 25, mỗi test rollback
```

Kết quả trên Neo4j 2026.10.2 (Cypher 5 và Cypher 25): 87/87 biểu thức,
21/21 mệnh đề, 1780/1780 truy vấn đầu-cuối (846 có vi phạm) đúng như ngữ
nghĩa hình thức; mọi trường hợp ngữ nghĩa cho `None` đều là lỗi trên Neo4j,
trừ `1.0 / 0` (Neo4j trả `Infinity`) và `DISTINCT` trên `1`, `1.0` (Neo4j gộp
thành một dòng), là hai trường hợp ngữ nghĩa không khẳng định.

## Giới hạn mô hình hóa (có chủ ý)

* Cypher: không có ghi dữ liệu, ORDER BY/SKIP/LIMIT, UNION, CALL/subquery, path,
  quan hệ vô hướng hoặc độ dài biến thiên, map, tham số, aggregate lồng trong
  biểu thức, sum/avg/min/max. So sánh `<` giữa list/node, pattern comprehension
  tham chiếu biến bị gán null, phép toán có kết quả không biểu diễn được cho
  `None` (không khẳng định).
* `exact_dom`: số toán học (int không tràn, real chính xác) cho cả OCL và Cypher;
  `neo4j_dom` cho kết quả đúng hoặc `None`, xem `neo4j_query_sound`.
* Chuỗi: ký tự 8-bit của Isabelle, hiểu là chuỗi Neo4j gồm các code point Latin-1.
* Thứ tự: thứ tự dòng của bảng không được mô hình hóa (bảng là multiset); thứ tự
  của list do `collect`/pattern comprehension tạo ra là phi tất định.
* OCL so với USE: số là số toán học (USE: so sánh Real có epsilon, Integer
  tràn kiểu Java); `sum` luôn trả Integer khi mọi phần tử là Integer (USE gõ
  theo kiểu phần tử tĩnh, ví dụ `0.0`), khác biệt không quan sát được trong
  fragment; navigation to-one có nhiều link là lỗi trong USE nhưng không xảy
  ra trong trạng thái thỏa `state_conforms`.
* Gom nhóm/DISTINCT: bằng nhau cấu trúc; nếu hai giá trị khác nhau có thể tương
  đương (`1` và `1.0`) thì kết quả là `None`.
* OCL: Set/Bag không lồng; không có Sequence/OrderedSet/tuple/phép toán người dùng.
* Code export: `compile`, `tr`, `typeof`, `inv_wf`, `build`, `oeval` xuất được ra Scala.
  `run_query` là đặc tả (bản ghi là hàm nên không có phép so sánh bằng thực thi được).
