theory QueryWellFormed
  imports Translation
begin

section \<open>The validation query passes Neo4j's semantic analysis\<close>

text \<open>
  Every variable that the generated query uses is in scope, the result
  columns of every WITH and RETURN are distinct, and every pattern is well
  formed.  The proof rests on the naming scheme of the translation: OCL
  variables become \<open>v_x\<close>, extents \<open>c_C\<close>, and generated names start with an
  underscore and are always bound by the rule that introduces them.
\<close>

lemma vn_inj[simp]: "vn x = vn y \<longleftrightarrow> x = y"
  by (simp add: vn_def)

lemma vn_diff: "vn ` (A - {x}) = vn ` A - {vn x}"
  by auto

lemma extv_inj[simp]: "extv C = extv D \<longleftrightarrow> C = D"
  by (simp add: extv_def)

lemma extv_ne[simp]: "gO \<noteq> extv D" "extv D \<noteq> gO" "selfv \<noteq> extv D" "extv D \<noteq> selfv"
  by (auto simp: extv_def)

subsection \<open>Free variables\<close>

fun ofree :: "oexpr \<Rightarrow> vname set" where
  "ofree (OVar x) = {x}"
| "ofree (OLet x T e b) = ofree e \<union> (ofree b - {x})"
| "ofree (OIf c t f) = ofree c \<union> ofree t \<union> ofree f"
| "ofree (OAttr e ak) = ofree e"
| "ofree (ONav e A d) = ofree e"
| "ofree (OUn op e) = ofree e"
| "ofree (OBin op a b) = ofree a \<union> ofree b"
| "ofree (OIter it s x b) = ofree s \<union> (ofree b - {x})"
| "ofree _ = {}"

lemma typeof_ofree: "typeof M C \<Gamma> e = Some T \<Longrightarrow> ofree e \<subseteq> dom \<Gamma>"
proof (induction e arbitrary: \<Gamma> T)
  case (OLet x T' e b)
  then show ?case by (fastforce split: option.splits if_splits)
next
  case (OIf c t f)
  then show ?case by (auto split: option.splits otype.splits stype.splits ptype.splits)
next
  case (OIter it s x b)
  then show ?case by (fastforce split: option.splits otype.splits)
qed (auto split: option.splits if_splits otype.splits stype.splits)

lemma fv_bind[simp]: "fv (bind v a b) = fv a \<union> (fv b - {v})"
  by (auto simp: bind_def ofv_def)

lemma fv_simps_aux[simp]:
  "fv (coalesce_false e) = fv e" "fv (size_of e) = fv e" "fv (int_lit i) = {}"
  "fv (eqv a b) = {a, b}"
  by (auto simp: coalesce_false_def size_of_def int_lit_def eqv_def ofv_def)

lemma fv_eq_body: "fv (eq_body k) \<subseteq> {gA, gB}"
  by (cases k) (auto simp: set_eq_c_def bag_eq_c_def count_in_def ofv_def)

lemma fv_tr_un: "fv (tr_un op e) \<subseteq> fv e"
  by (cases op) auto

lemma fv_tr_bin: "fv (tr_bin op a b) \<subseteq> fv a \<union> fv b"
proof (cases op)
  case (BEq k)
  then show ?thesis using fv_eq_body[of k] by (auto simp: tr_eq_def ofv_def)
next
  case (BNeq k)
  then show ?thesis using fv_eq_body[of k] by (auto simp: tr_eq_def ofv_def)
qed (auto simp: tr_divmod_def tr_member_def count_in_def ofv_def)

lemma fv_tr_iter: "fv (tr_iter it x s p) \<subseteq> fv s \<union> (fv p - {x})"
  by (cases it) (auto simp: ofv_def)

lemma fv_nav_list[simp]: "fv (nav_list \<Sigma> A d e) = fv e"
  by (auto simp: nav_list_def nav_pat_def opt_set_def ofv_def)

lemma fv_to_one[simp]: "fv (to_one l) = fv l"
  by (auto simp: to_one_def ofv_def)

theorem fv_tr: "fv (tr \<Sigma> M e) \<subseteq> vn ` ofree e \<union> {selfv} \<union> extv ` set (ext_classes e)"
proof (induction e)
  case (OLet x T e b)
  then show ?case by auto
next
  case (OIf c t f)
  then show ?case by (auto simp: ofv_def)
next
  case (ONav e A d)
  then show ?case by (auto split: option.splits)
next
  case (OUn op e)
  then show ?case using fv_tr_un[of op "tr \<Sigma> M e"] by auto
next
  case (OBin op a b)
  then show ?case using fv_tr_bin[of op "tr \<Sigma> M a" "tr \<Sigma> M b"] by (simp add: image_Un) blast
next
  case (OIter it s x b)
  then show ?case using fv_tr_iter[of it "vn x" "tr \<Sigma> M s" "tr \<Sigma> M b"]
    by (simp add: image_Un vn_diff) blast
qed auto

subsection \<open>Pattern comprehensions\<close>

lemma pc_wf_aux[simp]:
  "pc_wf (bind v a b) = (pc_wf a \<and> pc_wf b)"
  "pc_wf (coalesce_false e) = pc_wf e" "pc_wf (size_of e) = pc_wf e" "pc_wf (int_lit i)"
  "pc_wf (eqv x y)"
  by (auto simp: bind_def coalesce_false_def size_of_def int_lit_def eqv_def oall_def)

lemma pc_wf_eq_body[simp]: "pc_wf (eq_body k)"
  by (cases k) (auto simp: set_eq_c_def bag_eq_c_def count_in_def oall_def)

lemma pc_wf_tr_un[simp]: "pc_wf (tr_un op e) = pc_wf e"
  by (cases op) auto

lemma pc_wf_tr_bin: "pc_wf a \<Longrightarrow> pc_wf b \<Longrightarrow> pc_wf (tr_bin op a b)"
  by (cases op) (auto simp: tr_eq_def tr_divmod_def tr_member_def count_in_def oall_def)

lemma pc_wf_tr_iter: "pc_wf s \<Longrightarrow> pc_wf p \<Longrightarrow> pc_wf (tr_iter it x s p)"
  by (cases it) (auto simp: oall_def)

lemma pc_wf_nav[simp]: "pc_wf (nav_list \<Sigma> A d e) = pc_wf e" "pc_wf (to_one l) = pc_wf l"
  by (auto simp: nav_list_def nav_pat_def to_one_def pats_wf_def oall_def)

theorem pc_wf_tr: "pc_wf (tr \<Sigma> M e)"
  by (induction e) (auto intro: pc_wf_tr_bin pc_wf_tr_iter simp: oall_def split: option.splits)

subsection \<open>Scopes of the clauses\<close>

lemma preamble_scope:
  "distinct (prev @ Cs) \<Longrightarrow>
   clauses_scope (extv ` set prev) (preamble \<Sigma> prev Cs @ rest) =
   clauses_scope (extv ` set (prev @ Cs)) rest"
proof (induction Cs arbitrary: prev)
  case (Cons C Cs)
  have D: "distinct ((prev @ [C]) @ Cs)" using Cons.prems by simp
  have CP: "C \<notin> set prev" "distinct prev" using Cons.prems by auto
  have INJ: "inj_on extv A" for A by (simp add: inj_on_def)
  let ?S = "extv ` set prev \<union> (\<Union>p\<in>set [PPat (NPat (Some gO) [rs_label \<Sigma> C]) []]. ppat_vars p)"
  let ?items = "map (\<lambda>D. IExpr (EVar (extv D)) (extv D)) prev @ [IAgg ACollect False (EVar gO) (extv C)]"
  have S: "?S = insert gO (extv ` set prev)" by (auto simp: opt_set_def)
  have M: "clause_scope (extv ` set prev) (CMatch True [PPat (NPat (Some gO) [rs_label \<Sigma> C]) []] None)
           = Some (insert gO (extv ` set prev))"
    by (simp add: pats_wf_def where_ok_def opt_set_def Let_def insert_commute)
  have W: "items_wf (insert gO (extv ` set prev)) ?items"
    using CP INJ by (auto simp: items_wf_def expr_ok_def comp_def distinct_map)
  have A: "set (map item_alias ?items) = extv ` set (prev @ [C])" by auto
  have WI: "clause_scope (insert gO (extv ` set prev)) (CWith False ?items None) = Some (extv ` set (prev @ [C]))"
    using W A by (simp add: where_ok_def Let_def)
  show ?case
    using M WI Cons.IH[OF D] by simp
qed simp

theorem violation_query_wf:
  assumes WT: "inv_wf M I"
  shows "query_wf (violation_query \<Sigma> M I)"
proof -
  let ?b = "inv_body I" and ?Cs = "remdups (ext_classes (inv_body I))"
  let ?final = "CMatch False [PPat (NPat (Some selfv) [rs_label \<Sigma> (inv_ctx I)]) []]
                       (Some (ENot (coalesce_false (tr \<Sigma> M ?b))))"
  have T: "typeof M (inv_ctx I) Map.empty ?b = Some TBool" using WT by (simp add: inv_wf_def)
  have OF: "ofree ?b = {}" using typeof_ofree[OF T] by simp
  have FV: "fv (tr \<Sigma> M ?b) \<subseteq> insert selfv (extv ` set ?Cs)" using fv_tr[of \<Sigma> M ?b] OF by auto
  have PC: "pc_wf (tr \<Sigma> M ?b)" by (rule pc_wf_tr)
  have PRE: "clauses_scope {} (preamble \<Sigma> [] ?Cs @ [?final]) = clauses_scope (extv ` set ?Cs) [?final]"
    using preamble_scope[of "[]" ?Cs \<Sigma> "[?final]"] by simp
  have FIN: "clauses_scope (extv ` set ?Cs) [?final] = Some (insert selfv (extv ` set ?Cs))"
    using FV PC by (simp add: pats_wf_def where_ok_def expr_ok_def opt_set_def Let_def)
  show ?thesis
    unfolding violation_query_def using PRE FIN
    by (simp add: items_wf_def expr_ok_def)
qed

end
