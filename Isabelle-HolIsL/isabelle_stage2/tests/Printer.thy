theory Printer
  imports OCL_Cypher_Formal.Examples
begin

section \<open>Test-only printers: Cypher text and JSON\<close>

text \<open>
  These functions are not part of the verified development.  They turn the
  abstract syntax produced by @{const compile} and the graphs produced by
  @{const build} into Cypher text, so that they can be run on a real Neo4j.
  A bug here can only make a test fail; it cannot make a proof wrong.
  All names are quoted with backticks.  A Float literal \<open>n/d\<close> is printed
  as \<open>n.0\<close> or \<open>(n.0 / d.0)\<close>: IEEE division of two exact doubles is the
  correctly rounded quotient, i.e. the same double as the decimal literal.
\<close>

subsection \<open>Numbers and strings\<close>

text \<open>Digits are computed on \<open>int\<close>: without \<open>Code_Target_Nat\<close> the generated
  code represents \<open>nat\<close> in unary, which is unusable for 64-bit values.\<close>

primrec idigits_f :: "nat \<Rightarrow> int \<Rightarrow> string" where
  "idigits_f 0 n = []"
| "idigits_f (Suc f) n =
     (if n < 10 then [char_of (48 + nat n)]
      else idigits_f f (n div 10) @ [char_of (48 + nat (n mod 10))])"

definition int_str :: "int \<Rightarrow> string" where
  "int_str i = (if i < 0 then CHR ''-'' # idigits_f 40 (- i) else idigits_f 40 i)"

definition digits :: "nat \<Rightarrow> string" where "digits n = int_str (int n)"

definition real_rat :: "real \<Rightarrow> rat" where "real_rat r = (THE q. r = of_rat q)"

lemma real_rat_code [code]: "real_rat (Ratreal q) = q"
proof -
  have "(THE q'. (of_rat q :: real) = of_rat q') = q" by (rule the_equality) auto
  then show ?thesis by (simp add: real_rat_def)
qed

definition rat_str :: "rat \<Rightarrow> string" where
  "rat_str q = (case quotient_of q of (n, d) \<Rightarrow>
     if d = 1 then (if n < 0 then ''('' @ int_str n @ ''.0)'' else int_str n @ ''.0'')
     else ''('' @ int_str n @ ''.0 / '' @ int_str d @ ''.0)'')"

definition real_str :: "real \<Rightarrow> string" where "real_str r = rat_str (real_rat r)"

definition real_frac :: "real \<Rightarrow> string" where
  "real_frac r = (case quotient_of (real_rat r) of (n, d) \<Rightarrow> int_str n @ ''/'' @ int_str d)"

definition sepby :: "string \<Rightarrow> string list \<Rightarrow> string" where
  "sepby sep ss = (case ss of [] \<Rightarrow> [] | s # rest \<Rightarrow> s @ concat (map (\<lambda>t. sep @ t) rest))"

abbreviation commas :: "string list \<Rightarrow> string" where "commas \<equiv> sepby '', ''"

text \<open>Cypher string literal and quoted name.\<close>

definition sq :: "string \<Rightarrow> string" where
  "sq s = [CHR 0x27] @ concat (map (\<lambda>c. if c = CHR 0x27 \<or> c = CHR 0x5C then [CHR 0x5C, c] else [c]) s)
          @ [CHR 0x27]"

definition qid :: "string \<Rightarrow> string" where
  "qid s = [CHR 0x60] @ concat (map (\<lambda>c. if c = CHR 0x60 then [c, c] else [c]) s) @ [CHR 0x60]"

subsection \<open>Expressions, patterns, clauses, queries\<close>

fun lit_str :: "lit \<Rightarrow> string" where
  "lit_str LNull = ''null''"
| "lit_str (LBool b) = (if b then ''true'' else ''false'')"
| "lit_str (LInt i) = (if i < 0 then ''('' @ int_str i @ '')'' else int_str i)"
| "lit_str (LFloat r) = real_str r"
| "lit_str (LStr s) = sq s"

fun binop_str :: "cbinop \<Rightarrow> string" where
  "binop_str XAnd = ''AND''" | "binop_str XOr = ''OR''" | "binop_str XXor = ''XOR''"
| "binop_str XEq = ''=''" | "binop_str XNeq = ''<>''"
| "binop_str XLt = ''<''" | "binop_str XLe = ''<=''" | "binop_str XGt = ''>''" | "binop_str XGe = ''>=''"
| "binop_str XAdd = ''+''" | "binop_str XSub = ''-''" | "binop_str XMul = ''*''"
| "binop_str XDiv = ''/''" | "binop_str XMod = ''%''" | "binop_str XIn = ''IN''"

fun fun_str :: "cfun \<Rightarrow> string" where
  "fun_str FSize = ''size''" | "fun_str FHead = ''head''"
| "fun_str FCoalesce = ''coalesce''" | "fun_str FToFloat = ''toFloat''"

fun quant_str :: "quant \<Rightarrow> string" where
  "quant_str QAll = ''all''" | "quant_str QAny = ''any''" | "quant_str QNone = ''none''"

definition opt_str :: "string \<Rightarrow> string option \<Rightarrow> string" where
  "opt_str pre s = (case s of None \<Rightarrow> [] | Some t \<Rightarrow> pre @ t)"

definition vopt_str :: "vname option \<Rightarrow> string" where
  "vopt_str v = (case v of None \<Rightarrow> [] | Some x \<Rightarrow> qid x)"

fun npat_str :: "npat \<Rightarrow> string" where
  "npat_str (NPat v ls) = ''('' @ vopt_str v @ concat (map (\<lambda>l. '':'' @ qid l) ls) @ '')''"

fun rpat_str :: "rpat \<Rightarrow> string" where
  "rpat_str (RPat v ts d) =
     (let inner = ''['' @ vopt_str v @ (if ts = [] then [] else '':'' @ sepby ''|'' (map qid ts)) @ '']''
      in case d of DOut \<Rightarrow> ''-'' @ inner @ ''->'' | DIn \<Rightarrow> ''<-'' @ inner @ ''-'')"

fun ppat_str :: "ppat \<Rightarrow> string" where
  "ppat_str (PPat n hs) = npat_str n @ concat (map (\<lambda>(r, m). rpat_str r @ npat_str m) hs)"

definition atom :: "cexpr \<Rightarrow> string \<Rightarrow> string" where
  "atom e s = (case e of EVar _ \<Rightarrow> s | _ \<Rightarrow> ''('' @ s @ '')'')"

primrec cx :: "cexpr \<Rightarrow> string" where
  "cx (ELit l) = lit_str l"
| "cx (EVar x) = qid x"
| "cx (EProp e k) = atom e (cx e) @ ''.'' @ qid k"
| "cx (EHasLabel e l) = ''('' @ atom e (cx e) @ '':'' @ qid l @ '')''"
| "cx (EList es) = ''['' @ commas (map cx es) @ '']''"
| "cx (ENot e) = ''(NOT '' @ cx e @ '')''"
| "cx (ENeg e) = ''(-'' @ cx e @ '')''"
| "cx (EIsNull e) = ''('' @ cx e @ '' IS NULL)''"
| "cx (EIsNotNull e) = ''('' @ cx e @ '' IS NOT NULL)''"
| "cx (EBin op a b) = ''('' @ cx a @ '' '' @ binop_str op @ '' '' @ cx b @ '')''"
| "cx (EFun f es) = fun_str f @ ''('' @ commas (map cx es) @ '')''"
| "cx (ECase bs d) =
     ''(CASE'' @ concat (map (\<lambda>(c, r). '' WHEN '' @ c @ '' THEN '' @ r) (map (map_prod cx cx) bs))
     @ opt_str '' ELSE '' (map_option cx d) @ '' END)''"
| "cx (EListComp x l w p) =
     ''['' @ qid x @ '' IN '' @ cx l @ opt_str '' WHERE '' (map_option cx w)
     @ opt_str '' | '' (map_option cx p) @ '']''"
| "cx (EQuant q x l w) = quant_str q @ ''('' @ qid x @ '' IN '' @ cx l @ '' WHERE '' @ cx w @ '')''"
| "cx (EReduce a i x l e) =
     ''reduce('' @ qid a @ '' = '' @ cx i @ '', '' @ qid x @ '' IN '' @ cx l @ '' | '' @ cx e @ '')''"
| "cx (EPatComp p w e) = ''['' @ ppat_str p @ opt_str '' WHERE '' (map_option cx w) @ '' | '' @ cx e @ '']''"

fun item_str :: "item \<Rightarrow> string" where
  "item_str (IExpr e a) = cx e @ '' AS '' @ qid a"
| "item_str (IAgg f d e a) =
     (case f of ACount \<Rightarrow> ''count('' | ACollect \<Rightarrow> ''collect('') @ (if d then ''DISTINCT '' else [])
     @ cx e @ '') AS '' @ qid a"
| "item_str (ICountStar a) = ''count'' @ [CHR 0x28, CHR 0x2A, CHR 0x29] @ '' AS '' @ qid a"

fun clause_str :: "clause \<Rightarrow> string" where
  "clause_str (CMatch opt ps w) =
     (if opt then ''OPTIONAL '' else []) @ ''MATCH '' @ commas (map ppat_str ps) @ opt_str '' WHERE '' (map_option cx w)"
| "clause_str (CWith d is w) =
     ''WITH '' @ (if d then ''DISTINCT '' else []) @ commas (map item_str is) @ opt_str '' WHERE '' (map_option cx w)"
| "clause_str (CUnwind e x) = ''UNWIND '' @ cx e @ '' AS '' @ qid x"

fun query_str :: "query \<Rightarrow> string" where
  "query_str (Query cs d is) =
     concat (map (\<lambda>c. clause_str c @ [CHR 0x0A]) cs) @ ''RETURN '' @ (if d then ''DISTINCT '' else [])
     @ commas (map item_str is)"

subsection \<open>Graphs as a CREATE statement\<close>

fun gval_str :: "gval \<Rightarrow> string" where
  "gval_str (GBool b) = (if b then ''true'' else ''false'')"
| "gval_str (GInt i) = int_str i"
| "gval_str (GFloat r) = real_str r"
| "gval_str (GStr s) = sq s"

text \<open>Labels and keys are enumerated from the vocabulary of \<open>\<Sigma>\<close> and \<open>M\<close>, the
  only ones @{const build} uses.\<close>

definition graph_str :: "rep_spec \<Rightarrow> uml_model \<Rightarrow> pgraph \<Rightarrow> string" where
  "graph_str \<Sigma> M G =
     (let labs = remdups (map (rs_label \<Sigma>) (class_names M));
          keys = remdups (rs_id_key \<Sigma> # map (\<lambda>d. rs_attr_key \<Sigma> (attr_ref d)) (m_attrs M));
          nm = (\<lambda>n. ''n'' @ digits n);
          props = (\<lambda>n. concat (map (\<lambda>k. case pg_nprops G n k of None \<Rightarrow> [] | Some v \<Rightarrow> [qid k @ '': '' @ gval_str v]) keys));
          node = (\<lambda>n. ''('' @ nm n @ concat (map (\<lambda>l. '':'' @ qid l) (filter (\<lambda>l. l \<in> pg_labels G n) labs))
                      @ '' {'' @ commas (props n) @ ''})'');
          rel = (\<lambda>j. ''('' @ nm (pg_src G j) @ '')-[:'' @ qid (pg_type G j) @ '']->('' @ nm (pg_tgt G j) @ '')'')
      in if pg_nodes G = [] then [] else ''CREATE '' @ commas (map node (pg_nodes G) @ map rel (pg_rels G)))"

subsection \<open>JSON\<close>

definition jstr :: "string \<Rightarrow> string" where
  "jstr s = [CHR 0x22] @ concat (map (\<lambda>c. if c = CHR 0x22 \<or> c = CHR 0x5C then [CHR 0x5C, c]
                                          else if c = CHR 0x0A then [CHR 0x5C, CHR ''n''] else [c]) s)
            @ [CHR 0x22]"

definition jarr :: "string list \<Rightarrow> string" where "jarr xs = ''['' @ commas xs @ '']''"

definition jobj :: "(string \<times> string) list \<Rightarrow> string" where
  "jobj kvs = ''{'' @ commas (map (\<lambda>(k, v). jstr k @ '': '' @ v) kvs) @ ''}''"

fun cval_json :: "cval \<Rightarrow> string" where
  "cval_json CNull = jobj [(''t'', jstr ''null'')]"
| "cval_json (CBool b) = jobj [(''t'', jstr ''bool''), (''v'', if b then ''true'' else ''false'')]"
| "cval_json (CInt i) = jobj [(''t'', jstr ''int''), (''v'', jstr (int_str i))]"
| "cval_json (CFloat r) = jobj [(''t'', jstr ''float''), (''v'', jstr (real_frac r))]"
| "cval_json (CStr s) = jobj [(''t'', jstr ''str''), (''v'', jstr s)]"
| "cval_json (CList vs) = jobj [(''t'', jstr ''list''), (''v'', jarr (map cval_json vs))]"
| "cval_json (CNode n) = jobj [(''t'', jstr ''node''), (''v'', jstr (digits n))]"
| "cval_json (CRel n) = jobj [(''t'', jstr ''rel''), (''v'', jstr (digits n))]"

definition outcome_json :: "cval option \<Rightarrow> string" where
  "outcome_json u = (case u of None \<Rightarrow> jobj [(''t'', jstr ''none'')] | Some v \<Rightarrow> cval_json v)"

subsection \<open>Sanity checks of the printer\<close>

lemma
  "query_str (Query [CUnwind (EList [ELit (LInt 1), ELit (LInt (-2))]) ''x''] False
               [IExpr (EBin XAdd (EVar ''x'') (ELit (LFloat (3/2)))) ''y'', ICountStar ''n''])
   = ''UNWIND [1, (-2)] AS `x`'' @ [CHR 0x0A] @ ''RETURN (`x` + (3.0 / 2.0)) AS `y`, count(*) AS `n`''"
  by eval

value "query_str (the (compile \<Sigma>0 M0 I2))"
value "graph_str \<Sigma>0 M0 (build \<Sigma>0 M0 \<sigma>0)"

end
