theory Simulation
  imports Translation OCL_Cypher_Foundations.OclSemantics
begin

section \<open>Relating OCL values and Cypher values\<close>

text \<open>
  \<open>vrel\<close> is the value correspondence of the translation: undefined is
  \<open>null\<close>, scalars are themselves, an object is its node, and a Set or Bag
  (a multiset) is any list that enumerates it.  \<open>Ob\<close> is the set of object
  identifiers of the state.
\<close>

fun svrel :: "(oid \<Rightarrow> nat) \<Rightarrow> oid set \<Rightarrow> sval \<Rightarrow> cval \<Rightarrow> bool" where
  "svrel \<gamma> Ob SUndef c = (c = CNull)"
| "svrel \<gamma> Ob (SBoolV b) c = (c = CBool b)"
| "svrel \<gamma> Ob (SIntV i) c = (c = CInt i)"
| "svrel \<gamma> Ob (SRealV r) c = (c = CFloat r)"
| "svrel \<gamma> Ob (SStrV s) c = (c = CStr s)"
| "svrel \<gamma> Ob (SObjV ob) c = (ob \<in> Ob \<and> c = CNode (\<gamma> ob))"

definition mrel :: "(oid \<Rightarrow> nat) \<Rightarrow> oid set \<Rightarrow> sval multiset \<Rightarrow> cval list \<Rightarrow> bool" where
  "mrel \<gamma> Ob A ys \<longleftrightarrow> (\<exists>xs. mset xs = A \<and> list_all2 (svrel \<gamma> Ob) xs ys)"

fun vrel :: "(oid \<Rightarrow> nat) \<Rightarrow> oid set \<Rightarrow> oval \<Rightarrow> cval \<Rightarrow> bool" where
  "vrel \<gamma> Ob (VS s) c = svrel \<gamma> Ob s c"
| "vrel \<gamma> Ob (VC k A) c = (\<exists>ys. c = CList ys \<and> mrel \<gamma> Ob A ys)"

lemma svrel_null_iff: "svrel \<gamma> Ob x c \<Longrightarrow> (c = CNull \<longleftrightarrow> x = SUndef)"
  by (cases x) auto

lemma svrel_bool3:
  "svrel \<gamma> Ob x c \<Longrightarrow> sval_ty M \<sigma> x (SPrim TBoolean) \<Longrightarrow>
   (x = SUndef \<and> c = CNull) \<or> (\<exists>b. x = SBoolV b \<and> c = CBool b)"
  by (cases x) auto

lemma mrel_perm:
  assumes "mrel \<gamma> Ob A ys" "mset ys' = mset ys"
  shows "mrel \<gamma> Ob A ys'"
proof -
  obtain xs where X: "mset xs = A" "list_all2 (svrel \<gamma> Ob) xs ys"
    using assms(1) by (auto simp: mrel_def)
  have "list_all2 (\<lambda>y x. svrel \<gamma> Ob x y) ys xs" using X(2) by (simp add: list_all2_conv_all_nth)
  then obtain xs' where "list_all2 (\<lambda>y x. svrel \<gamma> Ob x y) ys' xs'" "mset xs' = mset xs"
    using list_all2_reorder_left_invariance assms(2) by metis
  then show ?thesis using X(1) by (auto simp: mrel_def list_all2_conv_all_nth)
qed

lemma mrel_length: "mrel \<gamma> Ob A ys \<Longrightarrow> length ys = size A"
  by (auto simp: mrel_def dest: list_all2_lengthD)

lemma mrel_perms:
  "list_all2 (svrel \<gamma> Ob) xs ys \<Longrightarrow> mset ys' = mset ys \<Longrightarrow> mrel \<gamma> Ob (mset xs) ys'"
  using mrel_perm[of \<gamma> Ob "mset xs" ys ys'] by (auto simp: mrel_def)

lemma list_all2_filter:
  assumes "list_all2 R xs ys" "\<And>x y. (x, y) \<in> set (zip xs ys) \<Longrightarrow> P x = Q y"
  shows "list_all2 R (filter P xs) (filter Q ys)"
  using assms by (induction rule: list_all2_induct) auto

lemma list_all2_length_filter:
  assumes "list_all2 R xs ys" "\<And>x y. (x, y) \<in> set (zip xs ys) \<Longrightarrow> P x = Q y"
  shows "length (filter P xs) = length (filter Q ys)"
  using list_all2_lengthD[OF list_all2_filter[OF assms]] .

lemma list_all2_ball_iff:
  assumes "list_all2 R xs ys" "\<And>x y. (x, y) \<in> set (zip xs ys) \<Longrightarrow> P x = Q y"
  shows "(\<forall>x\<in>set xs. P x) = (\<forall>y\<in>set ys. Q y)"
  using assms by (induction rule: list_all2_induct) auto

lemma list_all2_bex_iff:
  assumes "list_all2 R xs ys" "\<And>x y. (x, y) \<in> set (zip xs ys) \<Longrightarrow> P x = Q y"
  shows "(\<exists>x\<in>set xs. P x) = (\<exists>y\<in>set ys. Q y)"
  using assms by (induction rule: list_all2_induct) auto

lemma list_all2_in_zip:
  "list_all2 R xs ys \<Longrightarrow> (x, y) \<in> set (zip xs ys) \<Longrightarrow> R x y"
  by (induction rule: list_all2_induct) auto

lemma in_zip_fst: "(x, y) \<in> set (zip xs ys) \<Longrightarrow> x \<in> set xs"
  by (meson set_zip_leftD)

lemma in_zip_snd: "(x, y) \<in> set (zip xs ys) \<Longrightarrow> y \<in> set ys"
  by (meson set_zip_rightD)

text \<open>Pointwise evaluation of a list.\<close>

lemma those_map_rel:
  assumes "list_all2 R xs ys"
      and "\<And>x y. (x, y) \<in> set (zip xs ys) \<Longrightarrow> \<exists>c. g y = Some c \<and> Q x c"
  shows "\<exists>cs. those (map g ys) = Some cs \<and> list_all2 Q xs cs"
  using assms
proof (induction rule: list_all2_induct)
  case (Cons x xs y ys)
  then obtain c where "g y = Some c" "Q x c" by fastforce
  moreover obtain cs where "those (map g ys) = Some cs" "list_all2 Q xs cs"
    using Cons by fastforce
  ultimately show ?case by auto
qed simp

lemma oeq_sym: "oeq x y = oeq y x"
  by (cases x; cases y) auto


section \<open>Environments\<close>

text \<open>The Cypher record \<open>r\<close> simulates the OCL environment \<open>\<rho>\<close> with \<open>self = s\<close>:
  each OCL variable \<open>x\<close> is bound to a related value under \<open>v_x\<close>, \<open>self\<close> to
  the node of \<open>s\<close>, the extent variable of every class in \<open>Cs\<close> to an
  enumeration of the extent, and the pattern variable \<open>_t\<close> is free.\<close>

definition env_ok ::
  "uml_model \<Rightarrow> ostate \<Rightarrow> (oid \<Rightarrow> nat) \<Rightarrow> cname list \<Rightarrow> oid \<Rightarrow> oenv \<Rightarrow> crecord \<Rightarrow> bool" where
  "env_ok M \<sigma> \<gamma> Cs s \<rho> r \<longleftrightarrow>
     (\<forall>x v. \<rho> x = Some v \<longrightarrow> (\<exists>c. r (vn x) = Some c \<and> vrel \<gamma> (set (obj_ids \<sigma>)) v c)) \<and>
     r selfv = Some (CNode (\<gamma> s)) \<and>
     (\<forall>C\<in>set Cs. \<exists>ys. r (extv C) = Some (CList ys) \<and> mrel \<gamma> (set (obj_ids \<sigma>)) (extent M \<sigma> C) ys) \<and>
     r gT = None"

definition is_gen :: "vname \<Rightarrow> bool" where
  "is_gen g \<longleftrightarrow> take 1 g = ''_'' \<and> g \<noteq> gT"

lemma is_gen_simps[simp]:
  "is_gen gC" "is_gen gS" "is_gen gN" "is_gen gA" "is_gen gB" "is_gen gX" "is_gen gY"
  "is_gen gAcc" "is_gen gO"
  by (simp_all add: is_gen_def)

lemma gen_ne:
  assumes "is_gen g"
  shows "vn x \<noteq> g" "selfv \<noteq> g" "extv C \<noteq> g" "gT \<noteq> g"
  using assms by (auto simp: is_gen_def vn_def extv_def)

lemma vn_ne[simp]:
  "vn x \<noteq> selfv" "vn x \<noteq> extv C" "vn x \<noteq> gT" "vn x = vn y \<longleftrightarrow> x = y"
  "selfv \<noteq> vn x" "extv C \<noteq> vn x" "gT \<noteq> vn x"
  by (auto simp: vn_def extv_def)

lemma env_ok_gen:
  "env_ok M \<sigma> \<gamma> Cs s \<rho> r \<Longrightarrow> is_gen g \<Longrightarrow> env_ok M \<sigma> \<gamma> Cs s \<rho> (r(g \<mapsto> c))"
  unfolding env_ok_def using gen_ne[of g] by (auto simp: fun_upd_def)

lemma env_ok_var:
  "env_ok M \<sigma> \<gamma> Cs s \<rho> r \<Longrightarrow> vrel \<gamma> (set (obj_ids \<sigma>)) v c \<Longrightarrow>
   env_ok M \<sigma> \<gamma> Cs s (\<rho>(x \<mapsto> v)) (r(vn x \<mapsto> c))"
  unfolding env_ok_def by (auto simp: fun_upd_def)

lemma env_ok_mono: "env_ok M \<sigma> \<gamma> Cs s \<rho> r \<Longrightarrow> set Cs' \<subseteq> set Cs \<Longrightarrow> env_ok M \<sigma> \<gamma> Cs' s \<rho> r"
  unfolding env_ok_def by blast


section \<open>Reasoning about outcome sets\<close>

text \<open>\<open>allv A P\<close>: every outcome in \<open>A\<close> is a value satisfying \<open>P\<close> (no error).
  Together with \<open>A \<noteq> {}\<close> (\<open>ceval_in_ne\<close>) this says that the computation
  succeeds and every possible result satisfies \<open>P\<close>.\<close>

definition allv :: "'a outcomes \<Rightarrow> ('a \<Rightarrow> bool) \<Rightarrow> bool" where
  "allv A P \<longleftrightarrow> (\<forall>u\<in>A. \<exists>x. u = Some x \<and> P x)"

lemma allv_single[simp]: "allv {Some x} P = P x"
  by (simp add: allv_def)

lemma allv_insert[simp]: "allv (insert u A) P \<longleftrightarrow> (\<exists>x. u = Some x \<and> P x) \<and> allv A P"
  and allv_empty[simp]: "allv {} P"
  and allv_Un[simp]: "allv (A \<union> B) P \<longleftrightarrow> allv A P \<and> allv B P"
  by (auto simp: allv_def)

lemma allv_image_iff[simp]: "allv (f ` A) P \<longleftrightarrow> (\<forall>x\<in>A. \<exists>y. f x = Some y \<and> P y)"
  by (auto simp: allv_def)

lemma allvD: "allv A P \<Longrightarrow> u \<in> A \<Longrightarrow> \<exists>x. u = Some x \<and> P x"
  by (simp add: allv_def)

lemma allv_mono: "allv A P \<Longrightarrow> (\<And>x. P x \<Longrightarrow> Q x) \<Longrightarrow> allv A Q"
  by (fastforce simp: allv_def)

lemma allv_image:
  "allv A P \<Longrightarrow> (\<And>x. P x \<Longrightarrow> \<exists>y. f (Some x) = Some y \<and> Q y) \<Longrightarrow> allv (f ` A) Q"
  by (fastforce simp: allv_def)

lemma allv_image2:
  "allv A P \<Longrightarrow> allv B Q \<Longrightarrow> (\<And>x y. P x \<Longrightarrow> Q y \<Longrightarrow> \<exists>z. f (Some x, Some y) = Some z \<and> R z) \<Longrightarrow>
   allv (f ` (A \<times> B)) R"
  by (fastforce simp: allv_def)

lemma allv_bindS: "allv A P \<Longrightarrow> (\<And>x. P x \<Longrightarrow> allv (f x) Q) \<Longrightarrow> allv (bindS A f) Q"
  by (fastforce simp: allv_def mem_bindS)

lemma allv_eq_single: "allv A (\<lambda>x. x = v) \<Longrightarrow> A \<noteq> {} \<Longrightarrow> A = {Some v}"
  by (auto simp: allv_def)

text \<open>Independent outcomes for the members of a list.\<close>

lemma seqS_allv:
  assumes "ws \<in> seqS (map g ys)" "list_all2 R xs ys"
      and "\<And>x y. (x, y) \<in> set (zip xs ys) \<Longrightarrow> allv (g y) (Q x)"
  shows "\<exists>hs. ws = map Some hs \<and> list_all2 Q xs hs"
  using assms(2,1,3)
proof (induction arbitrary: ws rule: list_all2_induct)
  case Nil
  then show ?case by simp
next
  case (Cons x xs y ys)
  obtain w ws' where W: "ws = w # ws'" "w \<in> g y" "ws' \<in> seqS (map g ys)"
    using Cons.prems(1) by auto
  obtain h where H: "w = Some h" "Q x h" using allvD[OF Cons.prems(2)[of x y] W(2)] by auto
  obtain hs where "ws' = map Some hs" "list_all2 Q xs hs" using Cons.IH[OF W(3)] Cons.prems(2) by auto
  then show ?case using W H by (intro exI[of _ "h # hs"]) simp
qed

lemma list_all2_eq_map: "list_all2 (\<lambda>x h. h = g x) xs hs \<Longrightarrow> hs = map g xs"
  by (induction rule: list_all2_induct) auto


lemma image_bindS: "f None = None \<Longrightarrow> f ` bindS A g = bindS A (\<lambda>x. f ` g x)"
  unfolding bindS_def image_UN by (intro SUP_cong refl) (auto split: option.split)

lemma bindS_image: "bindS (map_option h ` A) f = bindS A (\<lambda>x. f (h x))"
  unfolding bindS_def by (auto split: option.splits)

section \<open>Evaluation of the building blocks\<close>

text \<open>Deterministic filter-and-map and reduce, the special cases of the
  semantics where every element has a single outcome.\<close>

fun c_comp :: "('a \<Rightarrow> cval option) \<Rightarrow> ('a \<Rightarrow> cval option) \<Rightarrow> 'a list \<Rightarrow> cval list option" where
  "c_comp W P [] = Some []"
| "c_comp W P (v # vs) =
     (case W v of
        Some (CBool True) \<Rightarrow>
          (case P v of None \<Rightarrow> None | Some y \<Rightarrow> map_option (Cons y) (c_comp W P vs))
      | Some (CBool False) \<Rightarrow> c_comp W P vs
      | Some CNull \<Rightarrow> c_comp W P vs
      | _ \<Rightarrow> None)"

lemma c_comp_o_zip: "c_comp_o (zip (map W vs) (map P vs)) = c_comp W P vs"
  by (induction vs) (auto split: option.splits cval.splits bool.splits)

fun c_reduce :: "(cval \<Rightarrow> cval \<Rightarrow> cval option) \<Rightarrow> cval \<Rightarrow> cval list \<Rightarrow> cval option" where
  "c_reduce f a [] = Some a"
| "c_reduce f a (v # vs) = (case f a v of None \<Rightarrow> None | Some a' \<Rightarrow> c_reduce f a' vs)"

lemma c_reduce_s_single: "(\<And>a v. f a v = {g a v}) \<Longrightarrow> c_reduce_s f a vs = {c_reduce g a vs}"
  by (induction vs arbitrary: a) (auto split: option.split)

lemma ceval_listcomp_det:
  assumes L: "ceval G r L = {Some (CList ys)}"
      and W: "\<And>y. y \<in> set ys \<Longrightarrow> wdefS (map_option (ceval G (r(x \<mapsto> y))) w) = {Wf y}"
      and P: "\<And>y. y \<in> set ys \<Longrightarrow> pdefS y (map_option (ceval G (r(x \<mapsto> y))) p) = {Pf y}"
  shows "ceval G r (EListComp x L w p) = {map_option CList (c_comp Wf Pf ys)}"
  using L by (simp add: seqS_map_single[OF W] seqS_map_single[OF P] c_comp_o_zip)

lemma ceval_quant_det:
  assumes L: "ceval G r L = {Some (CList ys)}"
      and W: "\<And>y. y \<in> set ys \<Longrightarrow> ceval G (r(x \<mapsto> y)) w = {Some (Wf y)}"
  shows "ceval G r (EQuant q x L w) = {c_quant q (map Wf ys)}"
proof -
  have "seqS (map (\<lambda>v. ceval G (r(x \<mapsto> v)) w) ys) = {map (\<lambda>y. Some (Wf y)) ys}"
    by (rule seqS_map_single[OF W])
  moreover have "those (map (\<lambda>y. Some (Wf y)) ys) = Some (map Wf ys)"
    by (induction ys) auto
  ultimately show ?thesis using L by simp
qed

lemma ceval_bind:
  "ceval G r (bind v a body) = bindS (ceval G r a) (\<lambda>c. ceval G (r(v \<mapsto> c)) body)"
proof -
  have L: "ceval G r (EList [a]) = map_option (\<lambda>c. CList [c]) ` ceval G r a"
    by (simp add: image_image) (intro image_cong refl, auto split: option.split)
  have IN: "(\<lambda>(ws, ps). map_option CList (c_comp_o (zip ws ps))) `
              (seqS [{Some (CBool True)}] \<times> seqS [B]) = map_option (\<lambda>y. CList [y]) ` B" for B
    by (force split: option.splits)
  have C: "ceval G r (EListComp v (EList [a]) None (Some body)) =
           bindS (ceval G r a) (\<lambda>c. map_option (\<lambda>y. CList [y]) ` ceval G (r(v \<mapsto> c)) body)"
    by (simp only: ceval_in.simps(13) L bindS_image cval.case list.map wdefS_simps pdefS_simps option.map IN)
  have FG: "Option.bind (those [map_option (\<lambda>y. CList [y]) u]) (c_fun FHead) = u" for u
    by (cases u) auto
  have H: "(\<lambda>u. Option.bind (those [u]) (c_fun FHead)) ` (map_option (\<lambda>y. CList [y]) ` B) = B" for B
    by (simp only: image_image FG image_ident)
  have "ceval G r (bind v a body) =
        (\<lambda>u. Option.bind (those [u]) (c_fun FHead)) ` ceval G r (EListComp v (EList [a]) None (Some body))"
    by (simp add: bind_def image_image del: ceval_in.simps(13))
  also have "\<dots> = bindS (ceval G r a) (\<lambda>c. ceval G (r(v \<mapsto> c)) body)"
    unfolding C by (subst image_bindS) (simp, simp only: H)
  finally show ?thesis .
qed

lemma ceval_case_mem:
  assumes "u \<in> ceval G r (ECase bs d)"
  shows "\<exists>cs vs dv. list_all2 (\<lambda>u b. u \<in> ceval G r (fst b)) cs bs \<and>
                    list_all2 (\<lambda>u b. u \<in> ceval G r (snd b)) vs bs \<and>
                    dv \<in> (case d of None \<Rightarrow> {Some CNull} | Some e \<Rightarrow> ceval G r e) \<and> u = c_case (zip cs vs) dv"
proof -
  from assms obtain p where
      P: "p \<in> (seqS (map fst (map (map_prod (ceval G r) (ceval G r)) bs)) \<times>
               seqS (map snd (map (map_prod (ceval G r) (ceval G r)) bs))) \<times>
              (case map_option (ceval G r) d of None \<Rightarrow> {Some CNull} | Some A \<Rightarrow> A)"
      "u = (\<lambda>((cs, vs), dv). c_case (zip cs vs) dv) p"
    unfolding ceval_in.simps(12) by blast
  obtain cs vs dv where "p = ((cs, vs), dv)" by (cases p) auto
  then show ?thesis using P by (cases d) (auto simp: mem_seqS list_all2_map2)
qed

lemma allv_case:
  assumes "\<And>cs vs dv. list_all2 (\<lambda>u b. u \<in> ceval G r (fst b)) cs bs \<Longrightarrow>
                      list_all2 (\<lambda>u b. u \<in> ceval G r (snd b)) vs bs \<Longrightarrow>
                      dv \<in> (case d of None \<Rightarrow> {Some CNull} | Some e \<Rightarrow> ceval G r e) \<Longrightarrow>
                      \<exists>y. c_case (zip cs vs) dv = Some y \<and> P y"
  shows "allv (ceval G r (ECase bs d)) P"
  unfolding allv_def
proof
  fix u assume "u \<in> ceval G r (ECase bs d)"
  then obtain cs vs dv where "list_all2 (\<lambda>u b. u \<in> ceval G r (fst b)) cs bs"
      "list_all2 (\<lambda>u b. u \<in> ceval G r (snd b)) vs bs"
      "dv \<in> (case d of None \<Rightarrow> {Some CNull} | Some e \<Rightarrow> ceval G r e)" "u = c_case (zip cs vs) dv"
    using ceval_case_mem by blast
  then show "\<exists>x. u = Some x \<and> P x" using assms by blast
qed

lemma ceval_coalesce_false:
  "ceval G r (coalesce_false e) = map_option (\<lambda>c. if c = CNull then CBool False else c) ` ceval G r e"
  by (simp add: coalesce_false_def image_image) (intro image_cong refl, auto split: option.split)

lemma ceval_size_of:
  "ceval G r (size_of e) = (\<lambda>u. Option.bind u (\<lambda>c. c_fun FSize [c])) ` ceval G r e"
  by (simp add: size_of_def image_image) (intro image_cong refl, auto split: option.split)

lemma ceval_eqv:
  assumes INJ: "inj_on \<gamma> Ob" and RA: "r a = Some ca" and RB: "r b = Some cb"
      and XA: "svrel \<gamma> Ob x ca" and YB: "svrel \<gamma> Ob y cb"
  shows "ceval G r (eqv a b) = {Some (CBool (oeq x y))}"
  using XA YB RA RB inj_onD[OF INJ]
  by (cases x; cases y) (auto simp: eqv_def)

text \<open>Evaluation of a Kleene-valued predicate over a list (quantifiers).\<close>

lemma c_quant_bools:
  "c_quant QAll (map (\<lambda>y. CBool (P y)) ys) = Some (CBool (\<forall>y\<in>set ys. P y))"
  "c_quant QAny (map (\<lambda>y. CBool (P y)) ys) = Some (CBool (\<exists>y\<in>set ys. P y))"
  "c_quant QNone (map (\<lambda>y. CBool (P y)) ys) = Some (CBool (\<not> (\<exists>y\<in>set ys. P y)))"
  by (auto simp: c_quant_def list_all_iff)

lemma those_map_Some: "(\<And>y. y \<in> set ys \<Longrightarrow> g y = Some (h y)) \<Longrightarrow> those (map g ys) = Some (map h ys)"
  by (induction ys) auto

lemma c_comp_filter:
  assumes "\<And>y. y \<in> set ys \<Longrightarrow> W y = Some (CBool (P y))"
  shows "c_comp W (\<lambda>y. Some y) ys = Some (filter P ys)"
  using assms by (induction ys) auto

lemma c_comp_map:
  assumes "\<And>y. y \<in> set ys \<Longrightarrow> P y = Some (h y)"
  shows "c_comp (\<lambda>_. Some (CBool True)) P ys = Some (map h ys)"
  using assms by (induction ys) auto

text \<open>Quantification with a Boolean predicate.\<close>

lemma quant_eval:
  assumes L: "ceval G r L = {Some (CList ys)}"
      and W: "\<And>y. y \<in> set ys \<Longrightarrow> ceval G (r(x \<mapsto> y)) w = {Some (CBool (P y))}"
  shows "ceval G r (EQuant QAll x L w) = {Some (CBool (\<forall>y\<in>set ys. P y))}"
    and "ceval G r (EQuant QAny x L w) = {Some (CBool (\<exists>y\<in>set ys. P y))}"
    and "ceval G r (EQuant QNone x L w) = {Some (CBool (\<not> (\<exists>y\<in>set ys. P y)))}"
  using ceval_quant_det[OF L W, of "QAll"] ceval_quant_det[OF L W, of "QAny"] ceval_quant_det[OF L W, of "QNone"]
  by (simp_all add: c_quant_bools[of "P" ys, unfolded comp_def])

lemma list_all2_zip_right: "list_all2 R xs ys \<Longrightarrow> y \<in> set ys \<Longrightarrow> \<exists>x. (x, y) \<in> set (zip xs ys)"
  by (induction rule: list_all2_induct) auto

lemma list_all2_map_zip:
  "list_all2 R xs ys \<Longrightarrow> (\<And>x y. (x, y) \<in> set (zip xs ys) \<Longrightarrow> Q (g x) (h y)) \<Longrightarrow>
   list_all2 Q (map g xs) (map h ys)"
  by (induction rule: list_all2_induct) auto

lemma length_filter_pos: "(0 < length (filter P xs)) = (\<exists>x\<in>set xs. P x)"
  by (induction xs) auto

lemma list_all2_right_rel: "list_all2 R xs ys \<Longrightarrow> y \<in> set ys \<Longrightarrow> \<exists>x\<in>set xs. R x y"
  by (induction rule: list_all2_induct) auto

end
