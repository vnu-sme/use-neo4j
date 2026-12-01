# Cấu trúc mã nguồn OCL2Cypher

Các file lớn được chia theo trách nhiệm. Các lớp quy tắc chuyển đổi là package-private; điểm vào biên dịch chính, adapter Neo4j và giao diện giữ API đang sử dụng.

## Đầu vào

Công cụ nhận `.use` cho mô hình, `.soil` cho snapshot và `.ocl` tùy chọn cho invariant riêng. Giao diện có trường **OCL File** (tùy chọn); để trống khi invariant nằm trong `.use`. File `.ocl` chứa các khai báo `context ... inv ...` theo cú pháp USE. Invariant trong `.use` và `.ocl` được nạp cùng nhau qua parser USE; tên invariant trùng được parser báo lỗi.

API: `UseSoilInput.load(usePath, soilPath)` hoặc `UseSoilInput.load(usePath, soilPath, oclPath)`, rồi gọi `ModelInputCompiler.compile`. Các phần mở rộng khác bị từ chối ở boundary với diagnostic `E_USE_SOIL_INPUT`.

`ModelInputBundle.preparedGraph` giữ graph đã dựng sau các kiểm tra đầu vào tại boundary USE/SOIL. API ba tham số của `ModelInputCompiler.compile` dùng lại graph này khi bundle có sẵn và chỉ dựng graph mới khi bundle chưa có; overload bốn tham số nhận một graph khác, kiểm thử dùng nó cho `E_GRAPH_MODEL_KEY`. Constructor năm tham số vẫn cho phép tạo bundle chưa có graph. Trong GUI, Compile giữ `FileCompilation`; Translate dùng lại kết quả khi input và invariant không đổi. Chọn invariant, nạp lại input hoặc bấm Compile sẽ làm mới trạng thái tương ứng. Execute dùng serialization đã có, đồng thời kiểm tra kết nối và tương thích namespace/encoding trong Neo4j.

Đã gỡ các reader và API Ecore/XMI, UML/XMI cùng dependency EMF. Các kiểu UML trong `source/model` vẫn biểu diễn mô hình nguồn USE và được phép chuyển đổi sử dụng.

| Thành phần | Trách nhiệm |
| --- | --- |
| `cypher/Realization` | Điều phối Q → Cypher AST, quản lý alias, tham số, lexical scope và điều kiện certification. |
| `cypher/ScalarRealization` | Logic ba giá trị, số học, equality, unary/binary và biểu diễn giá trị. |
| `cypher/CypherArtifacts` | Tạo và quan sát tagged value: payload, bottom, scalar, object và collection. |
| `cypher/NavigationRealization` | Thuộc tính, navigation, qualifier, association class và kiểm tra kiểu object. |
| `cypher/CollectionRealization` | Materialize plan, occurrence, collection, iterator và whole-collection bottom. |
| `frontend/OclFrontend` | Parser, token cursor và lexical scope. |
| `frontend/OclResolution` | Phân giải property/operation theo schema. |
| `frontend/OclTyping` | Conformance, join kiểu, coercion và suy kiểu collection rỗng. |
| `frontend/FrontendError` | Factory diagnostic `E_SM` dùng chung cho parser, resolution và typing. |
| `diagnostics/DiagnosticException` | Ngoại lệ không stack mang một diagnostic, dùng chung cho frontend và lowering. |
| `qcyp/QRewriter` | Duyệt Q theo cấu trúc và dựng lại các nhánh thay đổi; dùng chung cho tối ưu và thay navigation. |
| `qcyp/QKeys` | Khóa cấu trúc đơn ánh của cây Q: mọi chuỗi được ghi kèm độ dài, nên hai cây khác nhau không thể có cùng khóa. |
| `src/test/.../qcyp/QValidator`, `QBatchTranslator` | Hậu kiểm Q và thử nghiệm batch; không đóng gói vào JAR runtime. |
| `source/model/CapabilityMatrix` | Allowlist operation dùng tại runtime. |
| `src/test/.../trace` | `Trace`, `TraceCollector`, `TracingCompiler` phục vụ kiểm thử chuỗi chuyển đổi; không đóng gói vào JAR runtime. |
| `plugin/ui/Ocl2CypherDialog` | Điều phối tác vụ nạp graph, biên dịch, chạy query và hiển thị kết quả. |
| `plugin/ui/GraphCanvas` | Vẽ graph và tương tác node/edge. |
| `plugin/ui/WorkbenchStyle`, `LineNumbers` | Palette, tạo widget và số dòng editor. |
| `execution/Neo4jExecutionAdapter` | Kết nối, materialize graph và thực thi query. |
| `execution/Neo4jValueCodec` | Hợp đồng tham số, physical payload và đọc ID vi phạm. |
| `graph/SnapshotValidator` | Điều kiện đầu vào bổ sung: slot, kiểu đầu mút, qualifier, uniqueness và multiplicity. |
| `graph/Uml2GraphEncodingContract` | Từ vựng encoding dùng chung: label, relationship, property, codec và phiên bản. |

Các rule dùng cùng context của một lượt compilation để giữ thứ tự cấp alias/tham số, declaration identity và bind-once. Certification Integer/Real của worktree tiếp tục là điều kiện chấp nhận; các lớp mới dùng cùng đối tượng certificate của lượt compilation. Xử lý undefined, chia cho 0, Bag, equality collection và stable object ID vẫn thuộc các quy tắc hiện có.

Certificate chỉ giữ dữ liệu được dùng để quyết định: cận dưới/trên của Integer và miền giá trị của Real. Cây giải thích `rule/children` được bỏ; các kiểm tra tràn số, tổng trung gian, giá trị finite/exact binary64 và giới hạn kích thước miền vẫn được giữ. Kiểm thử kiểm tra kết quả miền số thay cho cấu trúc cây giải thích.

Phân phối biểu thức Q dùng pattern switch; điều kiện admission số được kiểm tra riêng trước khi chọn quy tắc. Các vòng parse `and/or/xor` dùng chung một helper, còn `implies` giữ cách parse riêng của worktree.

Collection số được truyền qua `let`, materialization và các phép collection;
phần tử và kết quả số học được kiểm tra tại từng biểu thức. `size` và `count`
có miền kết quả từ 0 đến INT64_MAX. Phép `div/mod` loại mẫu số 0 khỏi miền kết
quả xác định và sinh guard trả typed bottom; mẫu số của phép toán native được
bảo vệ bằng CASE. Kiểm tra Real giữ tương quan khi hai vế đọc cùng thuộc tính
trên cùng nguồn hoặc cùng declaration identity. Các cặp biểu thức độc lập tiếp
tục được xét trên miền kết hợp. Giới hạn tràn số và exact binary64 vẫn áp dụng.

Trong kiểm thử, `TracingCompiler.compile/lower/translate/realize/serialize` gọi compiler và ghi trace vào collector. Cả ba lớp trong package `trace` nằm ở `src/test/java`; UI và compiler chính không phụ thuộc chúng.

## Kiểm thử và dữ liệu hỗ trợ

`SemanticBoundaryRegressionTest` được chia thành:

- `ScalarBoundaryRegressionTest`: các trường hợp Boolean và số học.
- `CollectionBoundaryRegressionTest`: collection, materialization và iterator.
- `SemanticBoundaryRegressionTest`: các boundary nguồn, graph, scope và object/type trong invariant.
- `SemanticBoundaryFixtures`: helper dùng chung, không có state dùng chung giữa các test.

Giữ nguyên 48 test của nhóm boundary. Các lớp `caseStudy/CarRentalFixture`, `CaseStudyReplayer`, `LibraryCorpus`, `conformance/PropertyFixtures` và `frontend/GrammarConformance` nằm trong `src/test/java`. Chúng phục vụ regression/evaluation và không được đóng gói vào JAR production.

Witness, tên constructor, rule, oracle coverage và test ID của capability nằm trong `src/test/resources/operation-witnesses.tsv`, được đọc bởi `support/CapabilityEvidence`. Baseline test đối chiếu từng operation giữa dữ liệu kiểm thử và allowlist runtime; operation mới mặc định bị từ chối.

`CoreOracle`, `CoreInterpreter`, `QInterpreter`, `OclOps`, `CoreValidator` và `InstanceRepValidator` cũng nằm trong `src/test/java`: chúng phục vụ đối chiếu ngữ nghĩa và kiểm tra cấu trúc, không được compiler hay giao diện gọi. `ValidRepChecker`, `RepositorySchemaValidator` và `GraphEncodingValidator` cũng nằm trong test; bộ corpus gọi hậu kiểm một lần cho từng graph case study trước khi đối chiếu invariant.

Grammar `OCL.g4` nằm trong `src/test/antlr4`. Maven sinh parser ANTLR vào `target/generated-test-sources/antlr4`; parser và ANTLR runtime chỉ thuộc classpath kiểm thử. Parser chạy chính vẫn là `OclFrontend`. Các test grammar và precedence tiếp tục dùng cùng grammar, không thay đổi nội dung.

Đã bỏ lớp điều phối cũ `UseSoilNeo4jAction`, không có nơi gọi từ ứng dụng hoặc script. Luồng đang dùng tiếp tục nạp bằng `UseSoilInput`, tạo graph bằng `GraphBuilder` và thực thi qua `Neo4jExecutionAdapter`. Các API nội bộ không có nơi gọi đã bỏ: `Result.map`, `Boolean3.bool3Of`, `OclType.isBoolean/isReal/isString`, `StableIdDisambiguator.isUsed`, `UmlAssociation.isToMany/qualifierNames`; hai trường lưu giá trị suy ra đi kèm cũng được bỏ. Mã bên ngoài từng gọi các API này cần điều chỉnh khi nâng cấp.

`GraphBuilder` giữ các kiểm tra cục bộ khi dựng node, mã hóa giá trị và tạo liên kết, rồi kiểm tra các điều kiện nguồn còn lại bằng `SnapshotValidator` trước khi trả kết quả. Bước này chỉ đọc schema/snapshot, không quét hoặc đối chiếu graph đã dựng. `correspondence` là ánh xạ được tạo cùng các node; hậu kiểm ánh xạ nằm ở test. Adapter Neo4j giữ kiểm tra namespace/encoding của database nhưng không chạy lại hậu kiểm graph trong bộ nhớ. Hai helper `GraphModel.associationClassSourceParticipant/associationClassTargetParticipant` chỉ trả hằng số và đã được thay bằng các hằng `ASSOCIATION_CLASS_SOURCE_PARTICIPANT/ASSOCIATION_CLASS_TARGET_PARTICIPANT`. `MetamodelMapping.associationClassParticipant` chỉ nhận loại participant; khóa association tiếp tục được dùng trong định danh và bộ lọc thuộc tính tại các quy tắc chuyển đổi.

Adapter kiểm thử cũ `oracle/UseOracleAdapter` đã bỏ vì không có nơi sử dụng. Các test đối chiếu USE hiện dùng `execution/UseEvaluationAdapter`; các helper kiểm thử bỏ hoang được xóa, nhưng các phương thức test và chương trình kiểm tra thủ công vẫn được giữ.

Các file datatype/validator còn tương đối dài được giữ theo cấu trúc phép duyệt hiện tại. Việc tách dựa trên trách nhiệm độc lập; không đặt giới hạn số dòng cứng cho mọi file.

`QNode` là interface đóng cho hai họ `QExpr`/`QPlan`, cung cấp danh sách con và đếm tham chiếu theo identity. `QCypTranslator` sinh Q chuẩn rồi tối ưu, không hậu kiểm lại cây trong runtime. `QValidator` nằm trong `src/test/java`; helper kiểm thử và corpus thực nghiệm hậu kiểm Q sinh ra. `QBatchTranslator` cũng chỉ phục vụ kiểm thử. Ba node `IncludesFamily`, `CountFamily`, `SetAlgebra` và pass `NormQ` đã bỏ: translator chỉ sinh `Unary`/`Binary`, và `Q.thy` không có các constructor này. `QOptimizer` nhận mẫu `isUnique` trước khi rewrite các con, nên Bag ảnh được tính một lần kể cả khi thân có navigation lặp lại. Nhánh và danh sách con không đổi được giữ nguyên identity, tránh sao chép cây. Tham số trong `Realization` được tra theo tên bằng map, vẫn từ chối khai báo trùng tên nhưng khác kiểu hoặc giá trị.

`GraphModel` dùng chỉ mục kề khi đọc `outgoing`/`incoming`, thay cho quét toàn bộ cạnh ở mỗi lần gọi. Chỉ mục được dựng lại sau `addRelationship` hoặc khi số cạnh thay đổi qua collection view hiện có. Thứ tự cạnh, các occurrence song song, self-loop và danh sách kết quả độc lập với graph được giữ nguyên.

`graph/GraphObservation` giữ direct type, nhận diện slot có giá trị và helper phân giải thuộc tính đang dùng tại runtime. Các phép đọc giá trị thuộc tính, conformance, allInstances, navigation và association class nằm trong `src/test/.../graph/GraphTestObserver`, phục vụ Q oracle và hậu kiểm. Test observer dùng ánh xạ canonical cho thuộc tính và tái sử dụng catalogue theo `SchemaModel` bất biến cho navigation, không cache dữ liệu snapshot. `GraphFingerprint` thuộc package `execution`, giữ nguyên thuật toán hash.

API thực thi nhận `execute(session, serialized, publicParameters, graph)`. API xuất query Browser cũng chỉ nhận `Serializer.Serialized`; adapter không nhận AST hoặc tự serialize lại. Serialization giữ text, khai báo tham số và hợp đồng kết quả để bind đúng physical graph key và đọc đúng cột ID. `ExecutionResult` chỉ chứa `violationIds`. Muốn chạy một artifact vừa sinh, caller gọi `Serializer.serialize` trước; với `FileCompilation`, dùng luôn `serializedCypher()`.

Đã bỏ các overload không có nơi gọi: constructor `AssociationClassNavigation` thiếu hướng receiver, constructor `UmlAssociation` có `QualifierEnd` nhưng thiếu `AssociationKind`, và `Neo4jExecutionAdapter.execute` không nhận graph. Dùng factory hoặc constructor đầy đủ; luồng thực thi hiện tại truyền graph ở lời gọi `execute`. Mã bên ngoài từng gọi các overload cũ cần điều chỉnh.

`OmgDocument` chỉ giữ context class và constraint; tên biến context nằm trong `ExpressionInOcl.contextVariable`, không lưu thêm bản sao trên document. Constructor document nhận `span`, `contextClassKey`, `constraints`. Đã bỏ interface `CypherAst.Spanned` không có nơi sử dụng; span cụ thể của `CypherQuery` và `LocatedExpr` vẫn được giữ. Parser tài liệu kiểm tra Boolean trực tiếp cho invariant. Đã bỏ parser và API cho biểu thức VALUE độc lập.

Các test codec và graph view gọi trực tiếp `Neo4jValueCodec`, `GraphCanvas` trong cùng package, không đi qua wrapper chỉ dành cho test trên adapter hoặc dialog. Trace nằm trong mã kiểm thử; callback Swing/USE và các chương trình kiểm tra có `main` vẫn có vai trò riêng và được giữ.

`CypherAstWellFormednessValidator` nằm trong `src/test/java`. Test R-4 và ma trận
serialization kiểm tra AST sinh bởi `Realization.realize`; bộ corpus hậu kiểm
từng artifact được biên dịch thành công. Runtime dựng AST rồi serialize trực
tiếp, không duyệt lại toàn AST để hậu kiểm ở hai bước này.

## Encoding graph

Encoding 7.5 dùng chung kiểu cạnh `InstanceOf` cho `Object → UmlClass` và
`AttributeValue → Attribute`. `MetamodelMapping` vẫn giữ hai vai trò
`OBJECT_TYPING` và `SLOT_TYPING`, cùng stable key riêng; observer, query và hậu
kiểm phân biệt chúng bằng nhãn node đầu/cuối. Các phép đếm trong hậu kiểm cũng
tách theo nhãn, không đếm toàn bộ cạnh `InstanceOf` như một vai trò duy nhất.

Năm codec có tên không kèm `-v1`. Cách mã hóa payload giữ nguyên; định dạng khóa
`GraphKey-v1` không thay đổi. Phiên bản encoding toàn graph tăng từ 7.4 lên 7.5,
được lưu trên node Model và dùng trong kiểm tra tương thích database. Sau cập
nhật phải Load Graph và biên dịch lại invariant; không dùng query đã xuất của
encoding cũ. Load Graph thay namespace được công cụ quản lý trong một transaction.

## Chạy kiểm tra

Từ root worktree, chạy `mvn -pl ocl2cypher test` hoặc `package` trên Java 21 trở lên. Bảy test case study cần fixture `research/Case Study`, gồm dữ liệu library và `ER2REL/use-oracle`; khi thư mục này vắng mặt, các test đó được bỏ qua (skipped) thay vì báo lỗi. Các test Neo4j tùy chọn chỉ chạy khi có cấu hình môi trường tương ứng; mỗi test dùng một namespace riêng và xóa namespace đó sau khi chạy, trừ khi đặt `OCL2CYPHER_KEEP_E2E_GRAPHS=true` để giữ lại kiểm tra.

## Phạm vi biên dịch invariant

Pipeline công khai chỉ nhận invariant `context ... inv ...` và sinh query trả ID vi phạm. Đã bỏ `ValueQueryRequest`, `compileValueQuery`, `lowerValueQuery`, `CoreQuery`, lớp cha `CoreUnit` và nhánh VALUE trong translator, realization, trace và giải mã kết quả Neo4j.

`CoreInvariant` trực tiếp giữ tên, context, self và body. `QQuery` chỉ giữ predicate Boolean, context và self; bỏ mode, result shape, result type, plan root và identity flag ở root. Collection/plan vẫn xuất hiện bên trong predicate, phục vụ `select`, `collect`, `sum`, equality và các phép toán của invariant. Batch nhận danh sách invariant, không cần mode map.

`ExpressionChecks` chỉ nằm trong `src/test`: đưa biểu thức con vào một invariant Boolean để kiểm tra qua frontend/lowering/translation đang sử dụng. Các đối chiếu ngữ nghĩa biểu thức, undefined, scope và collection được giữ; công cụ không cung cấp luồng chạy VALUE độc lập. `TaggedCarrierDecoder` cũng chỉ nằm trong test để kiểm tra biểu diễn nội bộ; adapter thực thi chỉ nhận kết quả ID.

## Đợt dọn mã 2026-11-30

Mã chỉ phục vụ kiểm thử đã chuyển sang `src/test/java`, cùng package:
`input/UseSoilCompiler`, `runtime/Boolean3` (logic ba trị của oracle),
`graph/GraphKeyDecoder` (giải mã khóa, trước là `GraphKey.decode/isKind/requireCanonical`),
`graph/GraphValueDecoder` (trước là `GraphValueCodec.decode`),
`source/model/SnapshotObserver` (trước là `Snapshot.objectsOfClass/linkTargets/associationClassObjects`)
và `execution/Neo4jTestSupport` (thay `ExecutionRequest`, `ExecutionConfig`,
`checkAvailability`, `executeWithMaterializedGraph` của adapter).
`support/TestPipeline` là chuỗi frontend → lowering → graph → translation dùng chung cho test,
luôn hậu kiểm Q bằng `QValidator`.

Đã bỏ: `OclEquality` (đẳng thức toàn phần chính là `OclValue.equals`, và `hashCode` nhất quán với nó),
`TypeConformance.CoercionKind`, `Stage.S`, `Result.hasValue`, `FileCompilation.resolvedOcl`,
siêu dữ liệu không ai đọc trong `MetamodelMapping`/`MetamodelTranslator` (`KeyKind`, `sourceKind`,
`keyKind`, `sourceReference`, `targetKind`, `ClassBinding.objectTyping`),
record `MaterializedPlan`, các constructor chuyển tiếp của `NavigateOne`/`NavigateMany`/`CoreExpr.Navigation`,
`MANIFEST.MF` viết cứng (manifest do shade sinh từ `pom.xml`) và bốn chương trình `*Check` không có nơi chạy.

Neo4j: quan hệ được nối với node qua `elementId` trả về lúc tạo node, nên không còn ghi
thuộc tính tạm `_stableKey` và không cần index cho nó. `UseEvaluationAdapter` dựng trạng thái USE
bằng đúng hàm biên dịch và replay SOIL của loader (`UseSoilInputAdapter.useSystem`), nên tên đối tượng
phía USE và phía Neo4j luôn trùng nhau. Dialog chọn invariant theo `Context::Name`.

Đợt thứ hai cùng ngày: replay SOIL đăng ký tên đối tượng qua sự kiện `ObjectCreatedEvent`/`LinkInsertedEvent`
của USE thay vì duyệt toàn bộ đối tượng sau mỗi lệnh (nạp 20.000 Person giảm từ 62,6 s xuống 6,8 s; snapshot,
ID và fingerprint graph giống hệt bản cũ trên mọi ví dụ). Đã bỏ `QNode.QKind` và các phương thức `kind()`,
`MetamodelTranslator.NavigationBinding/ResultKind` (phân loại SCALAR/SET nằm ở `SchemaModel.Navigation.toMany()`),
`QualifierBinding.property`, `LinkDef.qualifierValuesForNavigation` và constructor `UmlAssociation` theo `QualifierEnd`;
qualifier của `UmlAssociation` nay có kiểu `List<UmlQualifier>`. Navigation tới một và tới nhiều đối tượng dùng chung
`NavigationRealization.patternFor`; hai lớp certificate dùng chung `GraphObservation.definedPayloads`.

Trong test, `caseStudy/ExpectedViolations` là bộ đọc duy nhất cho CSV `invariant,ids,classification`,
`CarRentalFixture.Executable.inNamespace` gom phần đổi namespace, và `support/ExperimentIO` giữ các helper
báo cáo chung của hai lớp `*IT`; phần lớn test biên dịch invariant qua `support/TestPipeline`.

Text Cypher sinh ra không đổi: toàn bộ test và corpus `example/` được đối chiếu từng byte trước và sau cả hai đợt dọn.
