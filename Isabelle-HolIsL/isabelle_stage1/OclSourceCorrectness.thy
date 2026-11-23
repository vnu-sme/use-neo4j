theory OclSourceCorrectness
  imports OclSourceSemantics Adequacy
begin

section \<open>Resolution preserves source values\<close>

lemma source_sem_equal_true:
  "sem_equal v (SBool True) = (v = SBool True)"
  by (cases v) (simp_all add: sem_equal_def)

theorem resolve_expr_preserves_source_value:
  assumes "infer_type M C \<Gamma> e = Some t"
  shows "eval_ocl M C \<Gamma> A N X s \<rho> e =
    eval_core A N X s \<rho> (resolve_expr M C \<Gamma> e)"
  using assms
proof (induction e arbitrary: \<Gamma> t \<rho>)
  case (OBool b) then show ?case by simp
next
  case (OInt i) then show ?case by simp
next
  case (OReal r) then show ?case by simp
next
  case (OString x) then show ?case by simp
next
  case OSelf then show ?case by simp
next
  case (OVar x) then show ?case by simp
next
  case (OLet x e body)
  then show ?case by (auto split: option.splits)
next
  case (OIf c a b)
  obtain ta tb where T: "infer_type M C \<Gamma> c = Some OTBool"
    "infer_type M C \<Gamma> a = Some ta" "infer_type M C \<Gamma> b = Some tb"
    using OIf.prems by (auto split: option.splits ocl_type.splits)
  show ?case using OIf.IH(1)[OF T(1)] OIf.IH(2)[OF T(2)] OIf.IH(3)[OF T(3)]
    by (simp split: sem_value.splits bool.splits)
next
  case (OAttr e a)
  then show ?case by (auto split: option.splits ocl_type.splits if_splits sem_value.splits)
next
  case (ONav e r)
  then show ?case by (auto simp: Let_def split: option.splits ocl_type.splits if_splits sem_value.splits)
next
  case (OAllInstances c)
  then show ?case by (auto split: if_splits)
next
  case (OUnary op e)
  then show ?case
    by (cases op; auto split: option.splits ocl_type.splits if_splits sem_value.splits)
next
  case (OBinary op a b)
  then show ?case by (auto split: option.splits)
next
  case (OSelect src x body)
  then show ?case
    by (auto simp: ocl_eval_collection_def split: option.splits ocl_type.splits if_splits sem_value.splits)
next
  case (OReject src x body)
  then show ?case
    by (auto simp: ocl_eval_collection_def sem_reject_def sem_select_filter
        source_sem_equal_true split: option.splits ocl_type.splits if_splits sem_value.splits)
next
  case (OCollect src x body)
  then show ?case
    by (auto simp: ocl_eval_collection_def split: option.splits ocl_type.splits if_splits sem_value.splits)
next
  case (OForAll src x body)
  then show ?case
    by (auto simp: ocl_eval_collection_def split: option.splits ocl_type.splits if_splits sem_value.splits)
next
  case (OExists src x body)
  then show ?case
    by (auto simp: ocl_eval_collection_def split: option.splits ocl_type.splits if_splits sem_value.splits)
qed

corollary front_preserves_source_value:
  assumes FRONT: "front M I = Some CI"
  shows "eval_core A N X s [] (core_inv_body CI) =
    eval_ocl M (inv_context I) [] A N X s [] (inv_body I)"
proof -
  have T: "infer_type M (inv_context I) [] (inv_body I) = Some OTBool"
    using front_success_implies_invariant_wf[OF FRONT]
    by (simp add: invariant_wf_def)
  have BODY: "core_inv_body CI = resolve_expr M (inv_context I) [] (inv_body I)"
    using FRONT unfolding front_def by (auto split: if_splits)
  show ?thesis using resolve_expr_preserves_source_value[OF T] by (simp add: BODY)
qed

context adequate_observations
begin

theorem front_preserves_direct_violations:
  assumes "front M I = Some CI"
  shows "ocl_violations M I context =
    ocl_source_violations M source_attr source_nav source_scan I context"
  using front_preserves_source_value[OF assms]
  by (auto simp: ocl_violations_def assms core_violations_def ocl_source_violations_def)

theorem compile_preserves_direct_violations:
  assumes COMPILE: "compile_invariant \<Sigma> M I = Some q"
      and CONTEXT: "graph_context = source_context"
  shows "query_violations q graph_context =
    ocl_source_violations M source_attr source_nav source_scan I source_context"
proof -
  obtain CI where FRONT: "front M I = Some CI"
    using COMPILE unfolding compile_invariant_def by (auto split: if_splits option.splits)
  show ?thesis using compile_invariant_preserves_violations[OF COMPILE CONTEXT]
    front_preserves_direct_violations[OF FRONT] by simp
qed

end

section \<open>Snapshot results with an independent source meaning\<close>

definition snapshot_ocl_violations ::
  "rep_spec \<Rightarrow> ocl_model \<Rightarrow> snapshot \<Rightarrow> ocl_invariant \<Rightarrow> oid set" where
  "snapshot_ocl_violations R M S I =
    ocl_source_violations M (snapshot_attr_observation R M S)
      (snapshot_nav_observation R S) (snapshot_scan_observation R M S) I
      (snapshot_scan_ids R M S (inv_context I))"

lemma snapshot_direct_violations_agree:
  assumes FRONT: "front M I = Some CI"
  shows "build_semantics.ocl_violations TYPE(ocl_expr) R M S M I
      (source_context_ids R M S CI) = snapshot_ocl_violations R M S I"
  using front_preserves_source_value[OF FRONT] front_preserves_context[OF FRONT]
  by (auto simp: build_semantics.ocl_violations_def FRONT
      build_semantics.core_violations_def snapshot_ocl_violations_def
      ocl_source_violations_def source_context_ids_def)

end
