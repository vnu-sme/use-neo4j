theory TaggedCorrectness
  imports TaggedGraph
begin

context tagged_graph
begin

section \<open>Correctness of the tagged realization\<close>

abbreviation ev :: "cname \<Rightarrow> type_env \<Rightarrow> oid \<Rightarrow> sem_env \<Rightarrow> ocl_expr \<Rightarrow> sem_value" where
  "ev C \<Gamma> s \<rho> e \<equiv> eval_ocl M C \<Gamma> oA oN oX s \<rho> e"

definition tr_ok :: "cname \<Rightarrow> type_env \<Rightarrow> ocl_expr \<Rightarrow> oid \<Rightarrow> bool" where
  "tr_ok C \<Gamma> e s \<longleftrightarrow>
     (\<forall>T \<rho> \<sigma>. infer_type M C \<Gamma> e = Some T \<longrightarrow> supported_expr M C \<Gamma> e \<longrightarrow> cy_profile M C \<Gamma> e \<longrightarrow>
        env_ok \<Gamma> \<rho> \<sigma> s \<longrightarrow>
        (\<exists>c. cx_eval \<omega> G \<sigma> (tr \<Sigma> M C \<Gamma> e) = Some c \<and> Rv T (ev C \<Gamma> s \<rho> e) c))"

lemma tr_okD:
  assumes "tr_ok C \<Gamma> e s" "infer_type M C \<Gamma> e = Some T" "supported_expr M C \<Gamma> e"
      "cy_profile M C \<Gamma> e" "env_ok \<Gamma> \<rho> \<sigma> s"
  shows "\<exists>c. cx_eval \<omega> G \<sigma> (tr \<Sigma> M C \<Gamma> e) = Some c \<and> Rv T (ev C \<Gamma> s \<rho> e) c"
  using assms unfolding tr_ok_def by blast

lemma body_ok_of:
  assumes IH: "tr_ok C ((x, t) # \<Gamma>) body s"
      and TY: "infer_type M C ((x, t) # \<Gamma>) body = Some Tb"
      and SU: "supported_expr M C ((x, t) # \<Gamma>) body" and PR: "cy_profile M C ((x, t) # \<Gamma>) body"
      and E: "env_ok \<Gamma> \<rho> \<sigma> s"
  shows "body_ok x (tr \<Sigma> M C ((x, t) # \<Gamma>) body) t Tb (\<lambda>v. ev C ((x, t) # \<Gamma>) s ((x, v) # \<rho>) body) \<sigma>"
  unfolding body_ok_def
proof (intro allI impI)
  fix z y tmp c0 assume TMP: "temp_name tmp" and RZ: "Rv t z y"
  have "env_ok ((x, t) # \<Gamma>) ((x, z) # \<rho>) ((vn x, y) # (tmp, c0) # \<sigma>) s"
    by (rule env_ok_bind[OF env_ok_temp[OF E TMP] RZ])
  then show "\<exists>c. cx_eval \<omega> G ((vn x, y) # (tmp, c0) # \<sigma>) (tr \<Sigma> M C ((x, t) # \<Gamma>) body) = Some c \<and>
                 Rv Tb ((\<lambda>v. ev C ((x, t) # \<Gamma>) s ((x, v) # \<rho>) body) z) c"
    using tr_okD[OF IH TY SU PR] by simp
qed

theorem tr_correct: "tr_ok C \<Gamma> e s"
proof (induction e arbitrary: \<Gamma>)
  case (OBool b) then show ?case by (auto simp: tr_ok_def valS_def)
next
  case (OInt i) then show ?case by (auto simp: tr_ok_def valS_def)
next
  case (OReal r) then show ?case by (auto simp: tr_ok_def valS_def)
next
  case (OString x) then show ?case by (auto simp: tr_ok_def valS_def)
next
  case OSelf
  show ?case unfolding tr_ok_def
  proof (intro allI impI)
    fix T \<rho> \<sigma> assume TY: "infer_type M C \<Gamma> OSelf = Some T" and E: "env_ok \<Gamma> \<rho> \<sigma> s"
    then have "T = OTObject C" by (simp split: if_splits)
    then show "\<exists>c. cx_eval \<omega> G \<sigma> (tr \<Sigma> M C \<Gamma> OSelf) = Some c \<and> Rv T (ev C \<Gamma> s \<rho> OSelf) c"
      using eval_self[OF E, of C] by simp
  qed
next
  case (OVar x)
  show ?case unfolding tr_ok_def
  proof (intro allI impI)
    fix T \<rho> \<sigma> assume TY: "infer_type M C \<Gamma> (OVar x) = Some T" and E: "env_ok \<Gamma> \<rho> \<sigma> s"
    then show "\<exists>c. cx_eval \<omega> G \<sigma> (tr \<Sigma> M C \<Gamma> (OVar x)) = Some c \<and> Rv T (ev C \<Gamma> s \<rho> (OVar x)) c"
      by (simp add: env_ok_def)
  qed
next
  case (OLet x e b)
  show ?case unfolding tr_ok_def
  proof (intro allI impI)
    fix T \<rho> \<sigma> assume TY: "infer_type M C \<Gamma> (OLet x e b) = Some T"
      and SU: "supported_expr M C \<Gamma> (OLet x e b)" and PR: "cy_profile M C \<Gamma> (OLet x e b)"
      and E: "env_ok \<Gamma> \<rho> \<sigma> s"
    obtain t where TE: "infer_type M C \<Gamma> e = Some t" and TB: "infer_type M C ((x, t) # \<Gamma>) b = Some T"
      using TY by (auto split: option.splits)
    have SE: "supported_expr M C \<Gamma> e" "supported_expr M C ((x, t) # \<Gamma>) b" using SU TE by simp_all
    have PE: "cy_profile M C \<Gamma> e" "cy_profile M C ((x, t) # \<Gamma>) b" using PR TE by simp_all
    obtain ce where CE: "cx_eval \<omega> G \<sigma> (tr \<Sigma> M C \<Gamma> e) = Some ce" "Rv t (ev C \<Gamma> s \<rho> e) ce"
      using tr_okD[OF OLet.IH(1) TE SE(1) PE(1) E] by blast
    have E2: "env_ok ((x, t) # \<Gamma>) ((x, ev C \<Gamma> s \<rho> e) # \<rho>) ((vn x, ce) # \<sigma>) s"
      by (rule env_ok_bind[OF E CE(2)])
    obtain cb where CB: "cx_eval \<omega> G ((vn x, ce) # \<sigma>) (tr \<Sigma> M C ((x, t) # \<Gamma>) b) = Some cb"
        "Rv T (ev C ((x, t) # \<Gamma>) s ((x, ev C \<Gamma> s \<rho> e) # \<rho>) b) cb"
      using tr_okD[OF OLet.IH(2) TB SE(2) PE(2) E2] by blast
    show "\<exists>c. cx_eval \<omega> G \<sigma> (tr \<Sigma> M C \<Gamma> (OLet x e b)) = Some c \<and> Rv T (ev C \<Gamma> s \<rho> (OLet x e b)) c"
      using CE CB TE by simp
  qed
next
  case (OIf c t f)
  show ?case unfolding tr_ok_def
  proof (intro allI impI)
    fix T \<rho> \<sigma> assume TY: "infer_type M C \<Gamma> (OIf c t f) = Some T"
      and SU: "supported_expr M C \<Gamma> (OIf c t f)" and PR: "cy_profile M C \<Gamma> (OIf c t f)"
      and E: "env_ok \<Gamma> \<rho> \<sigma> s"
    obtain tt tf where TC: "infer_type M C \<Gamma> c = Some OTBool"
        and TT: "infer_type M C \<Gamma> t = Some tt" and TF: "infer_type M C \<Gamma> f = Some tf"
        and BJ: "branch_join tt tf = Some T"
      using TY by (auto split: option.splits ocl_type.splits)
    have SC: "\<not> is_collection_type OTBool" by simp
    obtain cc where CC: "cx_eval \<omega> G \<sigma> (tr \<Sigma> M C \<Gamma> c) = Some cc" "Rv OTBool (ev C \<Gamma> s \<rho> c) cc"
      using tr_okD[OF OIf.IH(1) TC] SU PR E by auto
    let ?s1 = "(''_ic'', cc) # \<sigma>"
    have E1: "env_ok \<Gamma> \<rho> ?s1 s" by (rule env_ok_temp[OF E]) simp
    obtain ct where CT: "cx_eval \<omega> G ?s1 (tr \<Sigma> M C \<Gamma> t) = Some ct" "Rv tt (ev C \<Gamma> s \<rho> t) ct"
      using tr_okD[OF OIf.IH(2) TT _ _ E1] SU PR by auto
    obtain cf where CF: "cx_eval \<omega> G ?s1 (tr \<Sigma> M C \<Gamma> f) = Some cf" "Rv tf (ev C \<Gamma> s \<rho> f) cf"
      using tr_okD[OF OIf.IH(3) TF _ _ E1] SU PR by auto
    have JT: "coerced_type tt T = T" "coerced_type tf T = T" using branch_join_coerced[OF BJ] by auto
    obtain ct' where CT': "cx_eval \<omega> G ?s1 (coerce tt T (tr \<Sigma> M C \<Gamma> t)) = Some ct'"
                          "Rv T (ev C \<Gamma> s \<rho> t) ct'"
      using coerce_correct[OF CT, of T] JT by auto
    obtain cf' where CF': "cx_eval \<omega> G ?s1 (coerce tf T (tr \<Sigma> M C \<Gamma> f)) = Some cf'"
                          "Rv T (ev C \<Gamma> s \<rho> f) cf'"
      using coerce_correct[OF CF, of T] JT by auto
    have TRE: "tr \<Sigma> M C \<Gamma> (OIf c t f) =
               bind ''_ic'' (tr \<Sigma> M C \<Gamma> c)
                 (XCase [(isB (XVar ''_ic''), botX T),
                         (XBin XEq (pay (XVar ''_ic'')) (XBool True), coerce tt T (tr \<Sigma> M C \<Gamma> t))]
                    (coerce tf T (tr \<Sigma> M C \<Gamma> f)))"
      using TT TF BJ by simp
    show "\<exists>c'. cx_eval \<omega> G \<sigma> (tr \<Sigma> M C \<Gamma> (OIf c t f)) = Some c' \<and> Rv T (ev C \<Gamma> s \<rho> (OIf c t f)) c'"
      using Rv_bool[OF CC(2)]
    proof (elim disjE exE conjE)
      assume V: "ev C \<Gamma> s \<rho> c = SUndefined" "cc = valBotS OTBool"
      then show ?thesis using TRE CC(1) by (simp add: isB_def valBotS_def)
    next
      fix b assume V: "ev C \<Gamma> s \<rho> c = SBool b" "cc = valS OTBool (CVBool b)"
      then show ?thesis using TRE CC(1) CT' CF'
        by (cases b) (simp_all add: isB_def pay_def valS_def)
    qed
  qed
next
  case (OAttr e a)
  show ?case unfolding tr_ok_def
  proof (intro allI impI)
    fix T \<rho> \<sigma> assume TY: "infer_type M C \<Gamma> (OAttr e a) = Some T"
      and SU: "supported_expr M C \<Gamma> (OAttr e a)" and PR: "cy_profile M C \<Gamma> (OAttr e a)"
      and E: "env_ok \<Gamma> \<rho> \<sigma> s"
    obtain c where TE: "infer_type M C \<Gamma> e = Some (OTObject c)" and AR: "attribute_resolves M c a"
        and T: "T = ocl_type_of_model_type (attr_type (resolved_attribute M c a))"
      using TY by (auto split: option.splits ocl_type.splits if_splits)
    have PT: "T \<in> {OTBool, OTInt, OTReal, OTString}"
      using SU TY by (auto split: option.splits ocl_type.splits)
    obtain ce where CE: "cx_eval \<omega> G \<sigma> (tr \<Sigma> M C \<Gamma> e) = Some ce" "Rv (OTObject c) (ev C \<Gamma> s \<rho> e) ce"
      using tr_okD[OF OAttr.IH TE] SU PR E by auto
    have TRE: "tr \<Sigma> M C \<Gamma> (OAttr e a) =
               attr_plan (tr \<Sigma> M C \<Gamma> e) T (sigma_attr_key \<Sigma> (attr_key_of (resolved_attribute M c a)))"
      using TE T by (simp add: attr_plan_def Let_def)
    have EVE: "ev C \<Gamma> s \<rho> (OAttr e a) =
               (case ev C \<Gamma> s \<rho> e of SObject i \<Rightarrow> oA i (attr_key_of (resolved_attribute M c a)) | _ \<Rightarrow> SUndefined)"
      using TE AR by simp
    show "\<exists>c'. cx_eval \<omega> G \<sigma> (tr \<Sigma> M C \<Gamma> (OAttr e a)) = Some c' \<and> Rv T (ev C \<Gamma> s \<rho> (OAttr e a)) c'"
      using attr_correct[OF CE AR PT[unfolded T]] TRE EVE T by simp
  qed
next
  case (ONav e r)
  show ?case unfolding tr_ok_def
  proof (intro allI impI)
    fix T \<rho> \<sigma> assume TY: "infer_type M C \<Gamma> (ONav e r) = Some T"
      and SU: "supported_expr M C \<Gamma> (ONav e r)" and PR: "cy_profile M C \<Gamma> (ONav e r)"
      and E: "env_ok \<Gamma> \<rho> \<sigma> s"
    obtain c where TE: "infer_type M C \<Gamma> e = Some (OTObject c)" and NR: "navigation_resolves M c r"
      using TY by (auto split: option.splits ocl_type.splits if_splits)
    define n where "n = resolved_navigation M c r"
    have T: "T = navigation_result_type (nav_target_class n) (nav_target_mult n) (nav_target_unique n)"
      using TY TE NR by (simp add: n_def Let_def)
    obtain ce where CE: "cx_eval \<omega> G \<sigma> (tr \<Sigma> M C \<Gamma> e) = Some ce" "Rv (OTObject c) (ev C \<Gamma> s \<rho> e) ce"
      using tr_okD[OF ONav.IH TE] SU PR E by auto
    show "\<exists>c'. cx_eval \<omega> G \<sigma> (tr \<Sigma> M C \<Gamma> (ONav e r)) = Some c' \<and> Rv T (ev C \<Gamma> s \<rho> (ONav e r)) c'"
    proof (cases "upper_is_one (nav_target_mult n)")
      case True
      have TRE: "tr \<Sigma> M C \<Gamma> (ONav e r) = nav_one_plan (tr \<Sigma> M C \<Gamma> e) n (nav_target_class n)"
        using TE True by (simp add: nav_one_plan_def n_def Let_def)
      have EVE: "ev C \<Gamma> s \<rho> (ONav e r) =
                 (case ev C \<Gamma> s \<rho> e of SObject i \<Rightarrow> (case oN i n CKSet of [v] \<Rightarrow> v | _ \<Rightarrow> SUndefined)
                  | _ \<Rightarrow> SUndefined)"
        using TE NR True by (simp add: n_def Let_def split: sem_value.split)
      show ?thesis using nav_one_correct[OF CE, of n "nav_target_class n"] TRE EVE T True by simp
    next
      case False
      have TRE: "tr \<Sigma> M C \<Gamma> (ONav e r) =
                 nav_many_plan (tr \<Sigma> M C \<Gamma> e) n (nav_target_class n) T (nav_target_unique n)"
        using TE False T by (simp add: nav_many_plan_def n_def Let_def)
      have EVE: "ev C \<Gamma> s \<rho> (ONav e r) =
                 (case ev C \<Gamma> s \<rho> e of
                    SObject i \<Rightarrow> SCollection (oN i n (if nav_target_unique n then CKSet else CKBag))
                  | _ \<Rightarrow> SUndefined)"
        using TE NR False by (simp add: n_def Let_def split: sem_value.split)
      have T': "T = (if nav_target_unique n then OTSet (OTObject (nav_target_class n))
                     else OTBag (OTObject (nav_target_class n)))"
        using T False by simp
      show ?thesis using nav_many_correct[OF CE T'] TRE EVE by simp
    qed
  qed
next
  case (OAllInstances c)
  show ?case unfolding tr_ok_def
  proof (intro allI impI)
    fix T \<rho> \<sigma> assume TY: "infer_type M C \<Gamma> (OAllInstances c) = Some T"
    then have CN: "c \<in> class_names M" and T: "T = OTSet (OTObject c)" by (simp_all split: if_splits)
    have TRE: "tr \<Sigma> M C \<Gamma> (OAllInstances c) = scan_plan c" by (simp add: scan_plan_def)
    show "\<exists>c'. cx_eval \<omega> G \<sigma> (tr \<Sigma> M C \<Gamma> (OAllInstances c)) = Some c' \<and>
               Rv T (ev C \<Gamma> s \<rho> (OAllInstances c)) c'"
      using scan_correct[of \<sigma> c] TRE CN T by simp
  qed
next
  case (OUnary op e)
  show ?case unfolding tr_ok_def
  proof (intro allI impI)
    fix T \<rho> \<sigma> assume TY: "infer_type M C \<Gamma> (OUnary op e) = Some T"
      and SU: "supported_expr M C \<Gamma> (OUnary op e)" and PR: "cy_profile M C \<Gamma> (OUnary op e)"
      and E: "env_ok \<Gamma> \<rho> \<sigma> s"
    obtain S where TS: "infer_type M C \<Gamma> e = Some S"
      using TY by (cases op) (auto split: option.splits if_splits)
    have UT: "unop_typed op S T" by (rule unop_typed_of_infer[OF TY TS SU])
    obtain ce where CE: "cx_eval \<omega> G \<sigma> (tr \<Sigma> M C \<Gamma> e) = Some ce" "Rv S (ev C \<Gamma> s \<rho> e) ce"
      using tr_okD[OF OUnary.IH TS] SU PR E by auto
    obtain c' where C': "cx_eval \<omega> G ((''_u'', ce) # \<sigma>) (tr_unary op S (XVar ''_u'')) = Some c'"
        "Rv T (sem_unary op (ev C \<Gamma> s \<rho> e)) c'"
      using unop_correct[of "(''_u'', ce) # \<sigma>" ce S "ev C \<Gamma> s \<rho> e" op T] CE(2) UT by auto
    show "\<exists>c. cx_eval \<omega> G \<sigma> (tr \<Sigma> M C \<Gamma> (OUnary op e)) = Some c \<and> Rv T (ev C \<Gamma> s \<rho> (OUnary op e)) c"
      using CE(1) C' TS by simp
  qed
next
  case (OBinary op a b)
  show ?case unfolding tr_ok_def
  proof (intro allI impI)
    fix T \<rho> \<sigma> assume TY: "infer_type M C \<Gamma> (OBinary op a b) = Some T"
      and SU: "supported_expr M C \<Gamma> (OBinary op a b)" and PR: "cy_profile M C \<Gamma> (OBinary op a b)"
      and E: "env_ok \<Gamma> \<rho> \<sigma> s"
    obtain ta tb where TA: "infer_type M C \<Gamma> a = Some ta" and TB: "infer_type M C \<Gamma> b = Some tb"
      using TY by (auto split: option.splits)
    let ?O = "operand_type op ta tb"
    obtain ca where CA: "cx_eval \<omega> G \<sigma> (tr \<Sigma> M C \<Gamma> a) = Some ca" "Rv ta (ev C \<Gamma> s \<rho> a) ca"
      using tr_okD[OF OBinary.IH(1) TA] SU PR E by auto
    obtain ca' where CA': "cx_eval \<omega> G \<sigma> (coerce ta ?O (tr \<Sigma> M C \<Gamma> a)) = Some ca'"
        "Rv (coerced_type ta ?O) (ev C \<Gamma> s \<rho> a) ca'"
      using coerce_correct[OF CA] by blast
    let ?s1 = "(''_l'', ca') # \<sigma>"
    have E1: "env_ok \<Gamma> \<rho> ?s1 s" by (rule env_ok_temp[OF E]) simp
    obtain cb where CB: "cx_eval \<omega> G ?s1 (tr \<Sigma> M C \<Gamma> b) = Some cb" "Rv tb (ev C \<Gamma> s \<rho> b) cb"
      using tr_okD[OF OBinary.IH(2) TB _ _ E1] SU PR by auto
    obtain cb' where CB': "cx_eval \<omega> G ?s1 (coerce tb ?O (tr \<Sigma> M C \<Gamma> b)) = Some cb'"
        "Rv (coerced_type tb ?O) (ev C \<Gamma> s \<rho> b) cb'"
      using coerce_correct[OF CB] by blast
    let ?s2 = "(''_r'', cb') # ?s1"
    have BE: "binop_env ?s2 ca' cb'" by (simp add: binop_env_def)
    obtain c' where C': "cx_eval \<omega> G ?s2 (tr_binop op ?O (coerced_type tb ?O)) = Some c'"
        "Rv T (sem_binary op (ev C \<Gamma> s \<rho> a) (ev C \<Gamma> s \<rho> b)) c'"
      using binop_correct[OF TY TA TB PR BE CA'(2) CB'(2)] by blast
    show "\<exists>c. cx_eval \<omega> G \<sigma> (tr \<Sigma> M C \<Gamma> (OBinary op a b)) = Some c \<and> Rv T (ev C \<Gamma> s \<rho> (OBinary op a b)) c"
      using CA'(1) CB'(1) C' TA TB by (simp add: eval_bindPair)
  qed
next
  case (OSelect src x body)
  show ?case unfolding tr_ok_def
  proof (intro allI impI)
    fix T \<rho> \<sigma> assume TY: "infer_type M C \<Gamma> (OSelect src x body) = Some T"
      and SU: "supported_expr M C \<Gamma> (OSelect src x body)" and PR: "cy_profile M C \<Gamma> (OSelect src x body)"
      and E: "env_ok \<Gamma> \<rho> \<sigma> s"
    obtain T0 where TS: "infer_type M C \<Gamma> src = Some T0"
      using TY by (auto split: option.splits)
    let ?t = "elem_type T0"
    let ?bd = "tr \<Sigma> M C ((x, ?t) # \<Gamma>) body"
    let ?f = "\<lambda>v. ev C ((x, ?t) # \<Gamma>) s ((x, v) # \<rho>) body"
    have CT: "is_collection_type T0" using TY TS by (cases T0) (auto split: if_splits option.splits)
    have SS: "supported_expr M C \<Gamma> src" using SU by simp
    have SB: "supported_expr M C ((x, ?t) # \<Gamma>) body" using SU TS CT by (cases T0) auto
    have PS: "cy_profile M C \<Gamma> src" using PR by simp
    have PB: "cy_profile M C ((x, ?t) # \<Gamma>) body" using PR TS by simp
    obtain cs where CS: "cx_eval \<omega> G \<sigma> (tr \<Sigma> M C \<Gamma> src) = Some cs" "Rv T0 (ev C \<Gamma> s \<rho> src) cs"
      using tr_okD[OF OSelect.IH(1) TS SS PS E] by blast

    have TB: "infer_type M C ((x, ?t) # \<Gamma>) body = Some OTBool" and T: "T = T0"
      using TY TS by (cases T0; auto split: if_splits)+
    have B: "body_ok x ?bd ?t OTBool ?f \<sigma>" by (rule body_ok_of[OF OSelect.IH(2) TB SB PB E])
    have TRE: "tr \<Sigma> M C \<Gamma> (OSelect src x body) = materialize T0 (filterPlan True (vn x) (fromColl (tr \<Sigma> M C \<Gamma> src)) ?bd)"
      using TS by simp
    have EVE: "ev C \<Gamma> s \<rho> (OSelect src x body) =
               (case ev C \<Gamma> s \<rho> src of
                  SCollection xs \<Rightarrow> SCollection (filter (\<lambda>z. (?f z = SBool True) = True) xs)
                | _ \<Rightarrow> SUndefined)"
      using TS CT by (simp add: ocl_eval_collection_coll sem_select_filter sem_reject_def split: sem_value.split)
    show "\<exists>c. cx_eval \<omega> G \<sigma> (tr \<Sigma> M C \<Gamma> (OSelect src x body)) = Some c \<and> Rv T (ev C \<Gamma> s \<rho> (OSelect src x body)) c"
      using select_correct[OF CS CT B, of True] TRE EVE T by simp
  qed
next
  case (OReject src x body)
  show ?case unfolding tr_ok_def
  proof (intro allI impI)
    fix T \<rho> \<sigma> assume TY: "infer_type M C \<Gamma> (OReject src x body) = Some T"
      and SU: "supported_expr M C \<Gamma> (OReject src x body)" and PR: "cy_profile M C \<Gamma> (OReject src x body)"
      and E: "env_ok \<Gamma> \<rho> \<sigma> s"
    obtain T0 where TS: "infer_type M C \<Gamma> src = Some T0"
      using TY by (auto split: option.splits)
    let ?t = "elem_type T0"
    let ?bd = "tr \<Sigma> M C ((x, ?t) # \<Gamma>) body"
    let ?f = "\<lambda>v. ev C ((x, ?t) # \<Gamma>) s ((x, v) # \<rho>) body"
    have CT: "is_collection_type T0" using TY TS by (cases T0) (auto split: if_splits option.splits)
    have SS: "supported_expr M C \<Gamma> src" using SU by simp
    have SB: "supported_expr M C ((x, ?t) # \<Gamma>) body" using SU TS CT by (cases T0) auto
    have PS: "cy_profile M C \<Gamma> src" using PR by simp
    have PB: "cy_profile M C ((x, ?t) # \<Gamma>) body" using PR TS by simp
    obtain cs where CS: "cx_eval \<omega> G \<sigma> (tr \<Sigma> M C \<Gamma> src) = Some cs" "Rv T0 (ev C \<Gamma> s \<rho> src) cs"
      using tr_okD[OF OReject.IH(1) TS SS PS E] by blast

    have TB: "infer_type M C ((x, ?t) # \<Gamma>) body = Some OTBool" and T: "T = T0"
      using TY TS by (cases T0; auto split: if_splits)+
    have B: "body_ok x ?bd ?t OTBool ?f \<sigma>" by (rule body_ok_of[OF OReject.IH(2) TB SB PB E])
    have TRE: "tr \<Sigma> M C \<Gamma> (OReject src x body) = materialize T0 (filterPlan False (vn x) (fromColl (tr \<Sigma> M C \<Gamma> src)) ?bd)"
      using TS by simp
    have EVE: "ev C \<Gamma> s \<rho> (OReject src x body) =
               (case ev C \<Gamma> s \<rho> src of
                  SCollection xs \<Rightarrow> SCollection (filter (\<lambda>z. (?f z = SBool True) = False) xs)
                | _ \<Rightarrow> SUndefined)"
      using TS CT by (simp add: ocl_eval_collection_coll sem_select_filter sem_reject_def split: sem_value.split)
    show "\<exists>c. cx_eval \<omega> G \<sigma> (tr \<Sigma> M C \<Gamma> (OReject src x body)) = Some c \<and> Rv T (ev C \<Gamma> s \<rho> (OReject src x body)) c"
      using select_correct[OF CS CT B, of False] TRE EVE T by simp
  qed
next
  case (OCollect src x body)
  show ?case unfolding tr_ok_def
  proof (intro allI impI)
    fix T \<rho> \<sigma> assume TY: "infer_type M C \<Gamma> (OCollect src x body) = Some T"
      and SU: "supported_expr M C \<Gamma> (OCollect src x body)" and PR: "cy_profile M C \<Gamma> (OCollect src x body)"
      and E: "env_ok \<Gamma> \<rho> \<sigma> s"
    obtain T0 where TS: "infer_type M C \<Gamma> src = Some T0"
      using TY by (auto split: option.splits)
    let ?t = "elem_type T0"
    let ?bd = "tr \<Sigma> M C ((x, ?t) # \<Gamma>) body"
    let ?f = "\<lambda>v. ev C ((x, ?t) # \<Gamma>) s ((x, v) # \<rho>) body"
    have CT: "is_collection_type T0" using TY TS by (cases T0) (auto split: if_splits option.splits)
    have SS: "supported_expr M C \<Gamma> src" using SU by simp
    have SB: "supported_expr M C ((x, ?t) # \<Gamma>) body" using SU TS CT by (cases T0) auto
    have PS: "cy_profile M C \<Gamma> src" using PR by simp
    have PB: "cy_profile M C ((x, ?t) # \<Gamma>) body" using PR TS by simp
    obtain cs where CS: "cx_eval \<omega> G \<sigma> (tr \<Sigma> M C \<Gamma> src) = Some cs" "Rv T0 (ev C \<Gamma> s \<rho> src) cs"
      using tr_okD[OF OCollect.IH(1) TS SS PS E] by blast

    obtain U where TB: "infer_type M C ((x, ?t) # \<Gamma>) body = Some U" and NU: "\<not> is_collection_type U"
        and T: "T = OTBag U"
      using TY TS by (cases T0; auto split: if_splits option.splits)+
    have B: "body_ok x ?bd ?t U ?f \<sigma>" by (rule body_ok_of[OF OCollect.IH(2) TB SB PB E])
    have TRE: "tr \<Sigma> M C \<Gamma> (OCollect src x body) =
               materialize (OTBag U) (collectPlan (vn x) (fromColl (tr \<Sigma> M C \<Gamma> src)) ?bd)"
      using TS TB by simp
    have EVE: "ev C \<Gamma> s \<rho> (OCollect src x body) =
               (case ev C \<Gamma> s \<rho> src of SCollection xs \<Rightarrow> SCollection (map ?f xs) | _ \<Rightarrow> SUndefined)"
      using TS CT by (simp add: ocl_eval_collection_coll split: sem_value.split)
    show "\<exists>c. cx_eval \<omega> G \<sigma> (tr \<Sigma> M C \<Gamma> (OCollect src x body)) = Some c \<and>
              Rv T (ev C \<Gamma> s \<rho> (OCollect src x body)) c"
      using collect_correct[OF CS CT B NU] TRE EVE T by simp
  qed
next
  case (OForAll src x body)
  show ?case unfolding tr_ok_def
  proof (intro allI impI)
    fix T \<rho> \<sigma> assume TY: "infer_type M C \<Gamma> (OForAll src x body) = Some T"
      and SU: "supported_expr M C \<Gamma> (OForAll src x body)" and PR: "cy_profile M C \<Gamma> (OForAll src x body)"
      and E: "env_ok \<Gamma> \<rho> \<sigma> s"
    obtain T0 where TS: "infer_type M C \<Gamma> src = Some T0"
      using TY by (auto split: option.splits)
    let ?t = "elem_type T0"
    let ?bd = "tr \<Sigma> M C ((x, ?t) # \<Gamma>) body"
    let ?f = "\<lambda>v. ev C ((x, ?t) # \<Gamma>) s ((x, v) # \<rho>) body"
    have CT: "is_collection_type T0" using TY TS by (cases T0) (auto split: if_splits option.splits)
    have SS: "supported_expr M C \<Gamma> src" using SU by simp
    have SB: "supported_expr M C ((x, ?t) # \<Gamma>) body" using SU TS CT by (cases T0) auto
    have PS: "cy_profile M C \<Gamma> src" using PR by simp
    have PB: "cy_profile M C ((x, ?t) # \<Gamma>) body" using PR TS by simp
    obtain cs where CS: "cx_eval \<omega> G \<sigma> (tr \<Sigma> M C \<Gamma> src) = Some cs" "Rv T0 (ev C \<Gamma> s \<rho> src) cs"
      using tr_okD[OF OForAll.IH(1) TS SS PS E] by blast

    have TB: "infer_type M C ((x, ?t) # \<Gamma>) body = Some OTBool" and T: "T = OTBool"
      using TY TS by (cases T0; auto split: if_splits)+
    have B: "body_ok x ?bd ?t OTBool ?f \<sigma>" by (rule body_ok_of[OF OForAll.IH(2) TB SB PB E])
    have TRE: "tr \<Sigma> M C \<Gamma> (OForAll src x body) = quantifier False (vn x) (fromColl (tr \<Sigma> M C \<Gamma> src)) ?bd"
      using TS by simp
    have EVE: "ev C \<Gamma> s \<rho> (OForAll src x body) =
               (case ev C \<Gamma> s \<rho> src of
                  SCollection xs \<Rightarrow> (if False then sem_exists xs ?f else sem_forall xs ?f)
                | _ \<Rightarrow> SUndefined)"
      using TS CT by (simp add: ocl_eval_collection_coll split: sem_value.split)
    show "\<exists>c. cx_eval \<omega> G \<sigma> (tr \<Sigma> M C \<Gamma> (OForAll src x body)) = Some c \<and> Rv T (ev C \<Gamma> s \<rho> (OForAll src x body)) c"
      using quantifier_correct[OF CS CT B, of False] TRE EVE T by simp
  qed
next
  case (OExists src x body)
  show ?case unfolding tr_ok_def
  proof (intro allI impI)
    fix T \<rho> \<sigma> assume TY: "infer_type M C \<Gamma> (OExists src x body) = Some T"
      and SU: "supported_expr M C \<Gamma> (OExists src x body)" and PR: "cy_profile M C \<Gamma> (OExists src x body)"
      and E: "env_ok \<Gamma> \<rho> \<sigma> s"
    obtain T0 where TS: "infer_type M C \<Gamma> src = Some T0"
      using TY by (auto split: option.splits)
    let ?t = "elem_type T0"
    let ?bd = "tr \<Sigma> M C ((x, ?t) # \<Gamma>) body"
    let ?f = "\<lambda>v. ev C ((x, ?t) # \<Gamma>) s ((x, v) # \<rho>) body"
    have CT: "is_collection_type T0" using TY TS by (cases T0) (auto split: if_splits option.splits)
    have SS: "supported_expr M C \<Gamma> src" using SU by simp
    have SB: "supported_expr M C ((x, ?t) # \<Gamma>) body" using SU TS CT by (cases T0) auto
    have PS: "cy_profile M C \<Gamma> src" using PR by simp
    have PB: "cy_profile M C ((x, ?t) # \<Gamma>) body" using PR TS by simp
    obtain cs where CS: "cx_eval \<omega> G \<sigma> (tr \<Sigma> M C \<Gamma> src) = Some cs" "Rv T0 (ev C \<Gamma> s \<rho> src) cs"
      using tr_okD[OF OExists.IH(1) TS SS PS E] by blast

    have TB: "infer_type M C ((x, ?t) # \<Gamma>) body = Some OTBool" and T: "T = OTBool"
      using TY TS by (cases T0; auto split: if_splits)+
    have B: "body_ok x ?bd ?t OTBool ?f \<sigma>" by (rule body_ok_of[OF OExists.IH(2) TB SB PB E])
    have TRE: "tr \<Sigma> M C \<Gamma> (OExists src x body) = quantifier True (vn x) (fromColl (tr \<Sigma> M C \<Gamma> src)) ?bd"
      using TS by simp
    have EVE: "ev C \<Gamma> s \<rho> (OExists src x body) =
               (case ev C \<Gamma> s \<rho> src of
                  SCollection xs \<Rightarrow> (if True then sem_exists xs ?f else sem_forall xs ?f)
                | _ \<Rightarrow> SUndefined)"
      using TS CT by (simp add: ocl_eval_collection_coll split: sem_value.split)
    show "\<exists>c. cx_eval \<omega> G \<sigma> (tr \<Sigma> M C \<Gamma> (OExists src x body)) = Some c \<and> Rv T (ev C \<Gamma> s \<rho> (OExists src x body)) c"
      using quantifier_correct[OF CS CT B, of True] TRE EVE T by simp
  qed
qed



section \<open>The validation query\<close>

lemma row_correct:
  assumes TY: "infer_type M (inv_context I) [] (inv_body I) = Some OTBool"
      and SU: "supported_expr M (inv_context I) [] (inv_body I)"
      and PR: "cy_profile M (inv_context I) [] (inv_body I)"
      and N: "n \<in> pg_nodes G"
  shows "cx_row \<omega> G (tagged_query \<Sigma> M I) n =
         Some (if ev (inv_context I) [] n [] (inv_body I) \<noteq> SBool True then Some (CVStr n) else None)"
proof -
  let ?\<sigma> = "[(''self'', CVNode n)]"
  have E: "env_ok [] [] ?\<sigma> n" using N by (simp add: env_ok_def)
  obtain c where C: "cx_eval \<omega> G ?\<sigma> (tr \<Sigma> M (inv_context I) [] (inv_body I)) = Some c"
      and R: "Rv OTBool (ev (inv_context I) [] n [] (inv_body I)) c"
    using tr_okD[OF tr_correct TY SU PR E] by blast
  have ID: "pg_node_properties G n (sigma_id_key \<Sigma>) = Some (PGVString n)" using id_prop[OF N] .
  show ?thesis
    using Rv_bool[OF R]
  proof (elim disjE exE conjE)
    assume V: "ev (inv_context I) [] n [] (inv_body I) = SUndefined" "c = valBotS OTBool"
    then show ?thesis using C ID by (simp add: cx_row_def tagged_query_def valBotS_def cy_or_def)
  next
    fix b assume V: "ev (inv_context I) [] n [] (inv_body I) = SBool b" "c = valS OTBool (CVBool b)"
    then show ?thesis using C ID by (cases b) (simp_all add: cx_row_def tagged_query_def valS_def cy_or_def)
  qed
qed

theorem query_correct:
  assumes TY: "infer_type M (inv_context I) [] (inv_body I) = Some OTBool"
      and SU: "supported_expr M (inv_context I) [] (inv_body I)"
      and PR: "cy_profile M (inv_context I) [] (inv_body I)"
  shows "cx_run \<omega> G (tagged_query \<Sigma> M I) =
         Some (CVStr ` {i \<in> graph_scan_ids G (sigma_class_label \<Sigma> (inv_context I)).
                          ev (inv_context I) [] i [] (inv_body I) \<noteq> SBool True})"
proof -
  let ?L = "sigma_class_label \<Sigma> (inv_context I)"
  have SC: "cx_scan G (xq_label (tagged_query \<Sigma> M I)) = graph_scan_ids G ?L"
    by (simp add: cx_scan_def graph_scan_ids_def tagged_query_def)
  have ROW: "\<And>n. n \<in> graph_scan_ids G ?L \<Longrightarrow>
       cx_row \<omega> G (tagged_query \<Sigma> M I) n =
       Some (if ev (inv_context I) [] n [] (inv_body I) \<noteq> SBool True then Some (CVStr n) else None)"
    using row_correct[OF TY SU PR] by (simp add: graph_scan_ids_def)
  have "{r. \<exists>n\<in>graph_scan_ids G ?L. cx_row \<omega> G (tagged_query \<Sigma> M I) n = Some (Some r)} =
        CVStr ` {i \<in> graph_scan_ids G ?L. ev (inv_context I) [] i [] (inv_body I) \<noteq> SBool True}"
    using ROW by auto
  then show ?thesis using ROW SC by (simp add: cx_run_def)
qed

end

end
