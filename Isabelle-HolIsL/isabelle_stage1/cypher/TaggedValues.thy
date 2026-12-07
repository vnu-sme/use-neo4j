theory TaggedValues
  imports TaggedRealization
begin

section \<open>Correctness of the tagged realization under Cypher semantics\<close>

subsection \<open>Tagged values\<close>

definition valS :: "ocl_type \<Rightarrow> cy_val \<Rightarrow> cy_val" where
  "valS T p = CVMap [(kBot, CVBool False), (kType, CVStr (type_tag T)), (kVal, p)]"

definition valBotS :: "ocl_type \<Rightarrow> cy_val" where
  "valBotS T = CVMap [(kBot, CVBool True), (kType, CVStr (type_tag T)), (kVal, CVNull)]"

definition valC :: "ocl_type \<Rightarrow> cy_val list \<Rightarrow> bool \<Rightarrow> cy_val" where
  "valC T ys b =
     CVMap [(kBot, CVBool b), (kKind, CVStr (kind_tag T)),
            (kType, CVStr (if b then type_tag T else type_tag (elem_type T))),
            (kItems, CVList ys)]"

definition valBot :: "ocl_type \<Rightarrow> cy_val" where
  "valBot T = (if is_collection_type T then valC T [] True else valBotS T)"

text \<open>Payload of a defined scalar OCL value at static type T.  A Real-typed
  Integer is carried as a float (realizeCoerce INTEGER_TO_REAL).\<close>

fun spay :: "ocl_type \<Rightarrow> sem_value \<Rightarrow> cy_val option" where
  "spay OTBool (SBool b) = Some (CVBool b)"
| "spay OTInt (SInt i) = Some (CVInt i)"
| "spay OTReal (SReal r) = Some (CVFloat r)"
| "spay OTReal (SInt i) = Some (CVFloat (of_int i))"
| "spay OTString (SString s) = Some (CVStr s)"
| "spay (OTObject c) (SObject i) = Some (CVStr i)"
| "spay _ _ = None"

text \<open>Rv T v c: the Cypher value c carries the OCL value v of static type T.
  A collection is carried by a list of tagged elements that is pointwise
  related to some permutation of the OCL list (Cypher row order is not
  specified).\<close>

fun Rv :: "ocl_type \<Rightarrow> sem_value \<Rightarrow> cy_val \<Rightarrow> bool" where
  "Rv T SUndefined c = (c = valBot T)"
| "Rv (OTSet t) (SCollection xs) c =
     (\<not> is_collection_type t \<and> distinct xs \<and>
      (\<exists>ys zs. c = valC (OTSet t) ys False \<and> mset zs = mset xs \<and> list_all2 (Rv t) zs ys))"
| "Rv (OTBag t) (SCollection xs) c =
     (\<not> is_collection_type t \<and>
      (\<exists>ys zs. c = valC (OTBag t) ys False \<and> mset zs = mset xs \<and> list_all2 (Rv t) zs ys))"
| "Rv T v c = (\<exists>p. spay T v = Some p \<and> c = valS T p)"


abbreviation Rl :: "ocl_type \<Rightarrow> sem_value list \<Rightarrow> cy_val list \<Rightarrow> bool" where
  "Rl t xs ys \<equiv> \<exists>zs. mset zs = mset xs \<and> list_all2 (Rv t) zs ys"

definition pval :: "ocl_type \<Rightarrow> sem_value \<Rightarrow> cy_val" where
  "pval T v = (case spay T v of Some p \<Rightarrow> p | None \<Rightarrow> CVNull)"

lemma pval_undef[simp]: "pval T SUndefined = CVNull"
  by (simp add: pval_def)

lemma valBot_scalar[simp]: "\<not> is_collection_type T \<Longrightarrow> valBot T = valBotS T"
  by (simp add: valBot_def)

lemma valBot_coll[simp]: "is_collection_type T \<Longrightarrow> valBot T = valC T [] True"
  by (simp add: valBot_def)

lemma Rv_scalar:
  assumes "Rv T v c" "\<not> is_collection_type T"
  shows "(v = SUndefined \<and> c = valBotS T) \<or>
         (v \<noteq> SUndefined \<and> spay T v = Some (pval T v) \<and> c = valS T (pval T v))"
  using assms by (cases T; cases v) (auto simp: pval_def)

lemma Rv_scalar_defined:
  assumes "Rv T v c" "\<not> is_collection_type T" "v \<noteq> SUndefined"
  shows "spay T v = Some (pval T v) \<and> c = valS T (pval T v)"
  using Rv_scalar[OF assms(1,2)] assms(3) by blast

lemma Rv_coll:
  assumes "Rv T v c" "is_collection_type T"
  shows "(v = SUndefined \<and> c = valC T [] True) \<or>
         (\<exists>xs ys. v = SCollection xs \<and> c = valC T ys False \<and>
                  \<not> is_collection_type (elem_type T) \<and>
                  Rl (elem_type T) xs ys \<and>
                  (\<forall>t. T = OTSet t \<longrightarrow> distinct xs))"
  using assms by (cases T; cases v) auto

lemma Rv_valS: "spay T v = Some p \<Longrightarrow> \<not> is_collection_type T \<Longrightarrow> Rv T v (valS T p)"
  by (cases T; cases v) auto


subsection \<open>Reading tagged values\<close>

lemma get_valS[simp]:
  "cy_get G (valS T p) kBot = Some (CVBool False)"
  "cy_get G (valS T p) kVal = Some p"
  "cy_get G (valS T p) kType = Some (CVStr (type_tag T))"
  "cy_get G (valS T p) kItems = Some CVNull"
  by (simp_all add: valS_def)

lemma get_valBotS[simp]:
  "cy_get G (valBotS T) kBot = Some (CVBool True)"
  "cy_get G (valBotS T) kVal = Some CVNull"
  "cy_get G (valBotS T) kType = Some (CVStr (type_tag T))"
  by (simp_all add: valBotS_def)

lemma get_valC[simp]:
  "cy_get G (valC T ys b) kBot = Some (CVBool b)"
  "cy_get G (valC T ys b) kItems = Some (CVList ys)"
  by (simp_all add: valC_def)

lemma get_valBot_flag[simp]: "cy_get G (valBot T) kBot = Some (CVBool True)"
  by (simp add: valBot_def)

lemma Rv_flag: "Rv T v c \<Longrightarrow> cy_get G c kBot = Some (CVBool (v = SUndefined))"
  by (cases T; cases v) auto

lemma Rv_pay: "Rv T v c \<Longrightarrow> \<not> is_collection_type T \<Longrightarrow> cy_get G c kVal = Some (pval T v)"
  using Rv_scalar by fastforce

lemma Rv_type: "Rv T v c \<Longrightarrow> \<not> is_collection_type T \<Longrightarrow> cy_get G c kType = Some (CVStr (type_tag T))"
  using Rv_scalar by fastforce


subsection \<open>Evaluating the builders\<close>

lemma eval_bind[simp]:
  "cx_eval \<omega> G \<sigma> (bind x v b) =
   Option.bind (cx_eval \<omega> G \<sigma> v) (\<lambda>c. cx_eval \<omega> G ((x, c) # \<sigma>) b)"
  by (cases "cx_eval \<omega> G \<sigma> v")
     (auto simp: bind_def split: option.splits)

lemma eval_bindPair:
  "cx_eval \<omega> G \<sigma> (bindPair a b body) =
   Option.bind (cx_eval \<omega> G \<sigma> a) (\<lambda>ca.
     Option.bind (cx_eval \<omega> G ((''_l'', ca) # \<sigma>) b) (\<lambda>cb.
       cx_eval \<omega> G ((''_r'', cb) # (''_l'', ca) # \<sigma>) body))"
  by (simp add: bindPair_def)

lemma eval_tagS[simp]: "cx_eval \<omega> G \<sigma> (tagS T p) = map_option (valS T) (cx_eval \<omega> G \<sigma> p)"
  by (cases "cx_eval \<omega> G \<sigma> p") (simp_all add: tagS_def valS_def)

lemma eval_botS[simp]: "cx_eval \<omega> G \<sigma> (botS T) = Some (valBotS T)"
  by (simp add: botS_def valBotS_def)

lemma eval_tagC:
  "cx_eval \<omega> G \<sigma> its = Some (CVList ys) \<Longrightarrow>
   cx_eval \<omega> G \<sigma> (tagC T its (XBool b)) = Some (valC T ys b)"
  by (simp add: tagC_def valC_def)

lemma eval_botX[simp]: "cx_eval \<omega> G \<sigma> (botX T) = Some (valBot T)"
  by (simp add: botX_def valBot_def eval_tagC)

lemma eval_isB:
  "cx_eval \<omega> G \<sigma> e = Some c \<Longrightarrow> cy_get G c kBot = Some (CVBool b) \<Longrightarrow>
   cx_eval \<omega> G \<sigma> (isB e) = Some (CVBool b)"
  by (simp add: isB_def)

lemma eval_isB_Rv:
  "cx_eval \<omega> G \<sigma> e = Some c \<Longrightarrow> Rv T v c \<Longrightarrow>
   cx_eval \<omega> G \<sigma> (isB e) = Some (CVBool (v = SUndefined))"
  using eval_isB Rv_flag by blast

lemma eval_pay_Rv:
  "cx_eval \<omega> G \<sigma> e = Some c \<Longrightarrow> Rv T v c \<Longrightarrow> \<not> is_collection_type T \<Longrightarrow>
   cx_eval \<omega> G \<sigma> (pay e) = Some (pval T v)"
  using Rv_pay by (simp add: pay_def)

lemma eval_guarded:
  "cx_eval \<omega> G \<sigma> g = Some (CVBool b) \<Longrightarrow>
   cx_eval \<omega> G \<sigma> (guarded g T p) =
     (if b then Some (valBot T) else map_option (valS T) (cx_eval \<omega> G \<sigma> p))"
  by (simp add: guarded_def)



subsection \<open>Cypher string order and integer division agree with OCL\<close>

lemma of_char_inj: "(of_char a :: nat) = of_char b \<longleftrightarrow> a = b"
  by (metis char_of_char)

lemma cy_str_less_ocl: "cy_str_less x y = ocl_str_less x y"
proof (induction x arbitrary: y)
  case Nil then show ?case by (cases y) (simp_all add: cy_str_less_def)
next
  case (Cons a x)
  then show ?case
    by (cases y) (auto simp: cy_str_less_def of_char_inj)
qed

lemma ocl_str_less_irrefl: "\<not> ocl_str_less x x"
  by (induction x) auto

lemma ocl_str_less_trich: "ocl_str_less x y \<or> x = y \<or> ocl_str_less y x"
proof (induction x arbitrary: y)
  case Nil then show ?case by (cases y) auto
next
  case (Cons a x)
  have T: "\<And>b. (of_char a :: nat) < of_char b \<or> a = b \<or> (of_char b :: nat) < of_char a"
    using of_char_inj by (metis linorder_neqE_nat)
  show ?case
  proof (cases y)
    case Nil then show ?thesis by simp
  next
    case YC: (Cons b y')
    show ?thesis using T[of b] Cons.IH[of y'] YC by auto
  qed
qed

lemma ocl_str_less_asym: "ocl_str_less x y \<Longrightarrow> \<not> ocl_str_less y x"
proof (induction x arbitrary: y)
  case Nil then show ?case by (cases y) auto
next
  case (Cons a x)
  then show ?case by (cases y) auto
qed

lemma cmp_str_ocl:
  "cmp_str CLt x y = ocl_str_less x y"
  "cmp_str CLe x y = (\<not> ocl_str_less y x)"
  "cmp_str CGt x y = ocl_str_less y x"
  "cmp_str CGe x y = (\<not> ocl_str_less x y)"
  using ocl_str_less_trich[of x y] ocl_str_less_asym[of x y] ocl_str_less_asym[of y x]
        ocl_str_less_irrefl[of x]
  by (auto simp: cy_str_less_ocl)

lemma cy_int_div_ocl: "cy_int_div a b = ocl_int_quot a b"
  by (auto simp: cy_int_div_def ocl_int_quot_def sgn_if)

lemma cy_int_mod_ocl: "cy_int_mod a b = ocl_int_rem a b"
  by (simp add: cy_int_mod_def ocl_int_rem_def cy_int_div_ocl)


subsection \<open>Atomic tagged equality is OCL equality\<close>

lemma spay_eq:
  assumes "spay t v = Some p" "spay t w = Some q"
  shows "cy_eq p q = Some (CVBool (sem_equal v w))"
  using assms
  by (cases t; cases v; cases w) (auto simp: sem_equal_def)

lemma atomicEq_correct:
  assumes EL: "cx_eval \<omega> G \<sigma> l = Some c" and ER: "cx_eval \<omega> G \<sigma> r = Some d"
      and RC: "Rv t v c" and RD: "Rv t w d" and SC: "\<not> is_collection_type t"
  shows "cx_eval \<omega> G \<sigma> (atomicEq l r) = Some (CVBool (sem_equal v w))"
proof -
  have FL: "cx_eval \<omega> G \<sigma> (isB l) = Some (CVBool (v = SUndefined))"
    using eval_isB_Rv[OF EL RC] .
  have FR: "cx_eval \<omega> G \<sigma> (isB r) = Some (CVBool (w = SUndefined))"
    using eval_isB_Rv[OF ER RD] .
  have TL: "cx_eval \<omega> G \<sigma> (XProp l kType) = Some (CVStr (type_tag t))"
    using EL Rv_type[OF RC SC] by simp
  have TR: "cx_eval \<omega> G \<sigma> (XProp r kType) = Some (CVStr (type_tag t))"
    using ER Rv_type[OF RD SC] by simp
  have PL: "cx_eval \<omega> G \<sigma> (pay l) = Some (pval t v)"
    using eval_pay_Rv[OF EL RC SC] .
  have PR: "cx_eval \<omega> G \<sigma> (pay r) = Some (pval t w)"
    using eval_pay_Rv[OF ER RD SC] .
  show ?thesis
  proof (cases "v = SUndefined"; cases "w = SUndefined")
    assume "v \<noteq> SUndefined" "w \<noteq> SUndefined"
    then have "spay t v = Some (pval t v)" "spay t w = Some (pval t w)"
      using Rv_scalar_defined[OF RC SC] Rv_scalar_defined[OF RD SC] by blast+
    then have "cy_eq (pval t v) (pval t w) = Some (CVBool (sem_equal v w))"
      by (rule spay_eq)
    with \<open>v \<noteq> SUndefined\<close> \<open>w \<noteq> SUndefined\<close> show ?thesis
      using FL FR TL TR PL PR by (simp add: atomicEq_def cy_and_def cy_or_def)
  qed (use FL FR TL TR PL PR in \<open>auto simp: atomicEq_def cy_and_def cy_or_def sem_equal_def
           split: sem_value.splits\<close>)
qed

subsection \<open>Comprehensions and quantifiers over related lists\<close>

lemma cy_preds_rel:
  "list_all2 (\<lambda>z y. w y = Some (CVBool (P z))) zs ys \<Longrightarrow>
   cy_preds w ys = Some (map (\<lambda>z. CVBool (P z)) zs)"
proof (induction rule: list_all2_induct)
  case Nil then show ?case by (simp add: cy_preds_def)
next
  case (Cons z zs y ys)
  then show ?case
    by (auto simp: cy_preds_def split: option.splits if_splits)
qed

lemma cy_any_rel:
  "list_all2 (\<lambda>z y. w y = Some (CVBool (P z))) zs ys \<Longrightarrow>
   cy_any w ys = Some (CVBool (\<exists>z\<in>set zs. P z))"
  by (auto simp: cy_any_def cy_preds_rel)

lemma cy_all_rel:
  "list_all2 (\<lambda>z y. w y = Some (CVBool (P z))) zs ys \<Longrightarrow>
   cy_all w ys = Some (CVBool (\<forall>z\<in>set zs. P z))"
  by (auto simp: cy_all_def cy_preds_rel)

lemma cy_comp_rel:
  assumes "list_all2 (\<lambda>z y. w y = Some (CVBool (P z)) \<and>
                           (P z \<longrightarrow> (\<exists>r. p y = Some r \<and> S z r))) zs ys"
  shows "\<exists>rs. cy_comp w p ys = Some rs \<and> list_all2 S (filter P zs) rs"
  using assms
proof (induction rule: list_all2_induct)
  case Nil then show ?case by simp
next
  case (Cons z zs y ys)
  then show ?case by (cases "P z") auto
qed

lemma cy_comp_map_rel:
  assumes "list_all2 (\<lambda>z y. \<exists>r. p y = Some r \<and> S z r) zs ys"
  shows "\<exists>rs. cy_comp (\<lambda>_. Some (CVBool True)) p ys = Some rs \<and> list_all2 S zs rs"
  using cy_comp_rel[where P="\<lambda>_. True" and w="\<lambda>_. Some (CVBool True)" and p=p and S=S
                       and zs=zs and ys=ys] assms
  by (simp add: list_all2_conv_all_nth)

lemma list_all2_left_ex:
  assumes A: "list_all2 P xs ys" and X: "x \<in> set xs"
  shows "\<exists>y. P x y"
proof -
  obtain i where "i < length xs" "xs ! i = x" using X by (auto simp: in_set_conv_nth)
  then show ?thesis using list_all2_nthD[OF A] by blast
qed

subsection \<open>Permutations of OCL lists\<close>

lemma mset_eq_image_map:
  "mset ys = image_mset f M \<Longrightarrow> \<exists>zs. mset zs = M \<and> ys = map f zs"
proof (induction ys arbitrary: M)
  case Nil then show ?case by simp
next
  case (Cons y ys)
  then have "y \<in># image_mset f M" by (metis mset.simps(2) union_single_eq_member)
  then obtain x where X: "x \<in># M" "f x = y" by auto
  then obtain M' where M: "M = add_mset x M'" by (metis multi_member_split)
  have "mset ys = image_mset f M'" using Cons.prems X M by simp
  then obtain zs where "mset zs = M'" "ys = map f zs" using Cons.IH by blast
  then show ?case using M X by (intro exI[of _ "x # zs"]) simp
qed

lemma Rl_of_image:
  assumes "mset ys = image_mset g (mset xs)" "\<And>x. x \<in> set xs \<Longrightarrow> Rv t x (g x)"
  shows "Rl t xs ys"
proof -
  obtain zs where Z: "mset zs = mset xs" "ys = map g zs"
    using mset_eq_image_map[OF assms(1)] by blast
  have "set zs = set xs" using Z(1) by (metis set_mset_mset)
  then have "\<forall>z\<in>set zs. Rv t z (g z)" using assms(2) by auto
  then have "list_all2 (Rv t) zs ys"
    unfolding Z(2) list_all2_map2 by (auto intro: list.rel_refl_strong)
  then show ?thesis using Z(1) by blast
qed

lemma Rl_set: "mset zs = mset xs \<Longrightarrow> set zs = set xs"
  by (metis set_mset_mset)

lemma Rl_length: "mset zs = mset xs \<Longrightarrow> list_all2 P zs ys \<Longrightarrow> length ys = length xs"
  by (metis list_all2_lengthD size_mset)

lemma count_list_mset_eq: "mset zs = mset xs \<Longrightarrow> count_list zs v = count_list xs v"
  by (metis count_mset)

subsection \<open>Shapes of related scalar values\<close>

lemma Rv_bool: "Rv OTBool v c \<Longrightarrow>
  (v = SUndefined \<and> c = valBotS OTBool) \<or> (\<exists>b. v = SBool b \<and> c = valS OTBool (CVBool b))"
  by (cases v) auto

lemma Rv_int: "Rv OTInt v c \<Longrightarrow>
  (v = SUndefined \<and> c = valBotS OTInt) \<or> (\<exists>i. v = SInt i \<and> c = valS OTInt (CVInt i))"
  by (cases v) auto

lemma Rv_real: "Rv OTReal v c \<Longrightarrow>
  (v = SUndefined \<and> c = valBotS OTReal) \<or>
  (\<exists>r. v = SReal r \<and> c = valS OTReal (CVFloat r)) \<or>
  (\<exists>i. v = SInt i \<and> c = valS OTReal (CVFloat (of_int i)))"
  by (cases v) auto

lemma Rv_string: "Rv OTString v c \<Longrightarrow>
  (v = SUndefined \<and> c = valBotS OTString) \<or> (\<exists>s. v = SString s \<and> c = valS OTString (CVStr s))"
  by (cases v) auto


subsection \<open>Coercion\<close>

lemma coerce_correct:
  assumes E: "cx_eval \<omega> G \<sigma> e = Some c" and RV: "Rv S v c"
  shows "\<exists>c'. cx_eval \<omega> G \<sigma> (coerce S T e) = Some c' \<and> Rv (coerced_type S T) v c'"
proof (cases "S = OTInt \<and> T = OTReal")
  case True
  then have S: "S = OTInt" and T: "T = OTReal" by auto
  from Rv_int[OF RV[unfolded S]] show ?thesis
  proof (elim disjE exE conjE)
    assume "v = SUndefined" "c = valBotS OTInt"
    then show ?thesis using E
      by (simp add: coerce_def coerced_type_def S T guarded_def isB_def pay_def valBotS_def)
  next
    fix i assume "v = SInt i" "c = valS OTInt (CVInt i)"
    then show ?thesis using E
      by (simp add: coerce_def coerced_type_def S T guarded_def isB_def pay_def valS_def)
  qed
next
  case False
  then have "coerce S T e = e" "coerced_type S T = S"
    by (auto simp: coerce_def coerced_type_def)
  then show ?thesis using E RV by simp
qed

end
