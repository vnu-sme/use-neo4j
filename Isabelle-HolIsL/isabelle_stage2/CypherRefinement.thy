theory CypherRefinement
  imports CypherSemantics
begin

section \<open>Every numeric domain refines the exact semantics\<close>

text \<open>
  For every numeric domain \<open>D\<close>, every outcome of the \<open>D\<close>-semantics is
  matched by an outcome of the exact semantics that is the same value or
  that the \<open>D\<close>-outcome turned into \<open>None\<close>: restricting the numbers can
  only turn outcomes into \<open>None\<close>.  In particular every result that a
  query run with Neo4j's numbers (\<open>neo4j_dom\<close>) can return is a result of
  the exact semantics.
\<close>

definition ole :: "'a option \<Rightarrow> 'a option \<Rightarrow> bool" where
  "ole x y \<longleftrightarrow> (\<forall>v. x = Some v \<longrightarrow> y = Some v)"

lemma ole_refl[simp]: "ole x x"
  and ole_None[simp]: "ole None y"
  and ole_Some[simp]: "ole (Some v) y \<longleftrightarrow> y = Some v"
  by (auto simp: ole_def)

lemma oleD: "ole x y \<Longrightarrow> x = Some v \<Longrightarrow> y = Some v"
  by (simp add: ole_def)

lemma ole_bind: "ole x y \<Longrightarrow> (\<And>v. ole (f v) (g v)) \<Longrightarrow> ole (Option.bind x f) (Option.bind y g)"
  by (cases x) (auto simp: ole_def)

lemma ole_map: "ole x y \<Longrightarrow> ole (map_option f x) (map_option f y)"
  by (cases x) (auto simp: ole_def)

lemma ole_dchk: "ole x y \<Longrightarrow> ole (dchk D x) y"
  by (auto simp: ole_def dchk_def split: option.splits if_splits)

lemma ole_those: "list_all2 ole xs ys \<Longrightarrow> ole (those xs) (those ys)"
  by (induction rule: list_all2_induct) (auto simp: ole_def split: option.splits)

lemma list_all2_map_same: "(\<And>x. x \<in> set xs \<Longrightarrow> R (f x) (g x)) \<Longrightarrow> list_all2 R (map f xs) (map g xs)"
  by (induction xs) auto

lemma ole_c_case:
  "list_all2 (rel_prod ole ole) bs cs \<Longrightarrow> ole d e \<Longrightarrow> ole (c_case bs d) (c_case cs e)"
proof (induction rule: list_all2_induct)
  case (Cons x xs y ys)
  obtain c1 r1 where X: "x = (c1, r1)" by (cases x)
  obtain c2 r2 where Y: "y = (c2, r2)" by (cases y)
  have C: "ole c1 c2" and R: "ole r1 r2" using Cons.hyps(1) X Y by auto
  show ?case
  proof (cases c1)
    case (Some c)
    then have "c2 = Some c" using C by simp
    then show ?thesis using Some X Y R Cons.IH[OF Cons.prems]
      by (auto split: cval.splits bool.splits)
  qed (simp add: X)
qed simp

lemma ole_c_comp_o: "list_all2 (rel_prod ole ole) zs zs' \<Longrightarrow> ole (c_comp_o zs) (c_comp_o zs')"
proof (induction rule: list_all2_induct)
  case (Cons x xs y ys)
  obtain w1 p1 where X: "x = (w1, p1)" by (cases x)
  obtain w2 p2 where Y: "y = (w2, p2)" by (cases y)
  have W: "ole w1 w2" and P: "ole p1 p2" using Cons.hyps(1) X Y by auto
  show ?case
  proof (cases w1)
    case (Some c)
    then have "w2 = Some c" using W by simp
    then show ?thesis using Some X Y P Cons.IH
      by (cases p1) (auto split: cval.splits bool.splits intro: ole_map)
  qed (simp add: X)
qed simp

lemma list_all2_zip_rel:
  "list_all2 P as as' \<Longrightarrow> list_all2 Q bs bs' \<Longrightarrow> list_all2 (rel_prod P Q) (zip as bs) (zip as' bs')"
proof (induction arbitrary: bs bs' rule: list_all2_induct)
  case (Cons x xs y ys)
  then show ?case by (cases bs; cases bs') auto
qed simp

subsection \<open>Refinement of outcome sets\<close>

definition srel :: "('a \<Rightarrow> 'b \<Rightarrow> bool) \<Rightarrow> 'a set \<Rightarrow> 'b set \<Rightarrow> bool" where
  "srel R A B \<longleftrightarrow> (\<forall>a\<in>A. \<exists>b\<in>B. R a b)"

lemma srel_refl: "(\<And>a. R a a) \<Longrightarrow> srel R A A"
  by (auto simp: srel_def)

lemma srel_single: "R a b \<Longrightarrow> srel R {a} {b}"
  by (simp add: srel_def)

lemma srel_image: "srel R A B \<Longrightarrow> (\<And>a b. R a b \<Longrightarrow> S (f a) (g b)) \<Longrightarrow> srel S (f ` A) (g ` B)"
  by (fastforce simp: srel_def)

lemma srel_times: "srel R A B \<Longrightarrow> srel Q C D \<Longrightarrow> srel (rel_prod R Q) (A \<times> C) (B \<times> D)"
  by (fastforce simp: srel_def)

lemma srel_seqS: "list_all2 (srel R) As Bs \<Longrightarrow> srel (list_all2 R) (seqS As) (seqS Bs)"
proof (induction rule: list_all2_induct)
  case Nil
  then show ?case by (simp add: srel_def)
next
  case (Cons A As B Bs)
  show ?case
    unfolding seqS_Cons by (rule srel_image[OF srel_times[OF Cons.hyps(1) Cons.IH]]) auto
qed

lemma srel_bindS:
  assumes A: "srel ole A B" and F: "\<And>x. srel ole (f x) (g x)" and NE: "\<And>x. g x \<noteq> {}"
  shows "srel ole (bindS A f) (bindS B g)"
  unfolding srel_def
proof
  fix a assume "a \<in> bindS A f"
  then consider "None \<in> A" "a = None" | x where "Some x \<in> A" "a \<in> f x"
    by (auto simp: mem_bindS)
  then show "\<exists>b\<in>bindS B g. ole a b"
  proof cases
    case 1
    obtain b where B: "b \<in> B" using A 1(1) by (auto simp: srel_def)
    show ?thesis
    proof (cases b)
      case None
      then show ?thesis using B 1(2) by (auto simp: mem_bindS)
    next
      case (Some y)
      obtain c where "c \<in> g y" using NE[of y] by blast
      then have "c \<in> bindS B g" using B Some by (intro mem_bindSI) simp_all
      then show ?thesis using 1(2) by auto
    qed
  next
    case 2
    have "Some x \<in> B" using A 2(1) by (auto simp: srel_def)
    moreover obtain c where "c \<in> g x" "ole a c" using F[of x] 2(2) by (auto simp: srel_def)
    ultimately show ?thesis by (meson mem_bindSI)
  qed
qed

lemma choices_ole:
  assumes Z: "Z \<in> choices f A" and R: "\<And>x. srel ole (f x) (g x)"
  shows "\<exists>Z'\<in>choices g A. all_some Z \<longrightarrow> Z' = Z"
proof -
  have "\<forall>z\<in>set_mset Z. \<exists>b. b \<in> g (fst z) \<and> ole (snd z) b"
    using Z R by (force simp: srel_def choices_def)
  then obtain h where H: "\<forall>z\<in>set_mset Z. h z \<in> g (fst z) \<and> ole (snd z) (h z)"
    by (metis bchoice)
  let ?Z = "image_mset (\<lambda>z. (fst z, h z)) Z"
  have IN: "?Z \<in> choices g A"
    using Z H by (auto simp: choices_def multiset.map_comp comp_def)
  have "?Z = Z" if "all_some Z"
  proof -
    have "(fst z, h z) = z" if "z \<in># Z" for z
      using H \<open>all_some Z\<close> that by (cases z) (auto simp: all_some_def ole_def)
    then have "?Z = image_mset id Z" by (intro image_mset_cong) simp
    then show ?thesis by simp
  qed
  then show ?thesis using IN by blast
qed

lemma srel_choices_op:
  assumes R: "\<And>x. srel ole (f x) (g x)" and F: "\<And>Z. \<not> all_some Z \<Longrightarrow> F Z = None"
  shows "srel ole (F ` choices f A) (F ` choices g A)"
  unfolding srel_def
proof
  fix a assume "a \<in> F ` choices f A"
  then obtain Z where Z: "Z \<in> choices f A" "a = F Z" by blast
  obtain Z' where Z': "Z' \<in> choices g A" "all_some Z \<longrightarrow> Z' = Z" using choices_ole[OF Z(1) R] by blast
  have "ole a (F Z')" using Z(2) Z'(2) F by (cases "all_some Z") auto
  then show "\<exists>b\<in>F ` choices g A. ole a b" using Z'(1) by blast
qed

lemma srel_mmapS: "(\<And>x. srel ole (f x) (g x)) \<Longrightarrow> srel ole (mmapS f A) (mmapS g A)"
  and srel_mbindS: "(\<And>x. srel ole (f' x) (g' x)) \<Longrightarrow> srel ole (mbindS f' A) (mbindS g' A)"
  and srel_filterS: "(\<And>x. srel ole (P x) (Q x)) \<Longrightarrow> srel ole (filterS P A) (filterS Q A)"
  unfolding mmapS_def mbindS_def filterS_def by (rule srel_choices_op; simp)+

lemma srel_c_reduce_s:
  assumes R: "\<And>a v. srel ole (f a v) (g a v)" and NE: "\<And>a v. g a v \<noteq> {}"
  shows "srel ole (c_reduce_s f a vs) (c_reduce_s g a vs)"
proof (induction vs arbitrary: a)
  case Nil
  then show ?case by (simp add: srel_def)
next
  case (Cons v vs)
  have "c_reduce_s g a' vs \<noteq> {}" for a' using NE by (rule c_reduce_s_ne)
  then show ?case by (simp only: c_reduce_s.simps) (rule srel_bindS[OF R Cons.IH])
qed

lemma ole_bin_in: "ole va va' \<Longrightarrow> ole vb vb' \<Longrightarrow> ole (bin_in D op va vb) (bin_in exact_dom op va' vb')"
  by (cases va; cases vb) (auto simp: bin_in_def ole_def dchk_def split: option.splits if_splits)

lemma srel_ole_refl: "srel ole A A"
  by (rule srel_refl) simp

subsection \<open>Expressions\<close>

lemma srel_wdefS:
  "(\<And>e. w = Some e \<Longrightarrow> srel ole (f e) (g e)) \<Longrightarrow> srel ole (wdefS (map_option f w)) (wdefS (map_option g w))"
  by (cases w) (simp_all add: srel_ole_refl)

lemma srel_pdefS:
  "(\<And>e. p = Some e \<Longrightarrow> srel ole (f e) (g e)) \<Longrightarrow> srel ole (pdefS v (map_option f p)) (pdefS v (map_option g p))"
  by (cases p) (simp_all add: srel_ole_refl)

lemma wdefS_ceval_ne[simp]: "wdefS (map_option (ceval_in D G r) w) \<noteq> {}"
  by (cases w) (simp_all add: ceval_in_ne)

lemma pdefS_ceval_ne[simp]: "pdefS v (map_option (ceval_in D G r) p) \<noteq> {}"
  by (cases p) (simp_all add: ceval_in_ne)

lemma ole_c_comp_o_zip:
  "list_all2 ole a a' \<Longrightarrow> list_all2 ole b b' \<Longrightarrow> ole (c_comp_o (zip a b)) (c_comp_o (zip a' b'))"
  by (rule ole_c_comp_o[OF list_all2_zip_rel])

lemma srel_comp:
  assumes "list_all2 (srel ole) Ws Ws'" "list_all2 (srel ole) Ps Ps'"
  shows "srel ole ((\<lambda>(ws, ps). c_comp_o (zip ws ps)) ` (seqS Ws \<times> seqS Ps))
                  ((\<lambda>(ws, ps). c_comp_o (zip ws ps)) ` (seqS Ws' \<times> seqS Ps'))"
  by (rule srel_image[OF srel_times[OF srel_seqS[OF assms(1)] srel_seqS[OF assms(2)]]])
     (auto intro: ole_c_comp_o_zip)

theorem ceval_refines: "srel ole (ceval_in D G r e) (ceval G r e)"
proof (induction e arbitrary: r)
  case (ELit l)
  then show ?case by (simp only: ceval_in.simps dchk_exact) (intro srel_single ole_dchk ole_refl)
next
  case (EVar x)
  then show ?case by (simp add: srel_ole_refl)
next
  case (EProp e k)
  then show ?case
    by (simp only: ceval_in.simps dchk_exact) (rule srel_image, assumption, intro ole_dchk ole_bind, simp_all)
next
  case (EHasLabel e l)
  then show ?case by (simp only: ceval_in.simps) (rule srel_image, assumption, intro ole_bind, simp_all)
next
  case (EList es)
  have "list_all2 (srel ole) (map (ceval_in D G r) es) (map (ceval G r) es)"
    using EList.IH by (intro list_all2_map_same)
  then show ?case
    by (simp only: ceval_in.simps) (rule srel_image[OF srel_seqS], assumption, intro ole_map ole_those)
next
  case (ENot e)
  then show ?case by (simp only: ceval_in.simps) (rule srel_image, assumption, intro ole_bind, simp_all)
next
  case (ENeg e)
  then show ?case
    by (simp only: ceval_in.simps dchk_exact) (rule srel_image, assumption, intro ole_dchk ole_bind, simp_all)
next
  case (EIsNull e)
  then show ?case by (simp only: ceval_in.simps) (rule srel_image, assumption, rule ole_map)
next
  case (EIsNotNull e)
  then show ?case by (simp only: ceval_in.simps) (rule srel_image, assumption, rule ole_map)
next
  case (EBin op a b)
  then show ?case
    by (simp only: ceval_in.simps) (rule srel_image[OF srel_times], assumption+, auto simp del: bin_in_exact intro: ole_bin_in)
next
  case (EFun f es)
  have "list_all2 (srel ole) (map (ceval_in D G r) es) (map (ceval G r) es)"
    using EFun.IH by (intro list_all2_map_same)
  then show ?case
    by (simp only: ceval_in.simps dchk_exact)
       (rule srel_image[OF srel_seqS], assumption, intro ole_dchk ole_bind ole_those, simp_all)
next
  case (ECase bs d)
  have L1: "list_all2 (srel ole) (map fst (map (map_prod (ceval_in D G r) (ceval_in D G r)) bs))
                                 (map fst (map (map_prod (ceval G r) (ceval G r)) bs))"
    using ECase.IH(1) by (auto intro!: list_all2_map_same simp: fsts.simps)
  have L2: "list_all2 (srel ole) (map snd (map (map_prod (ceval_in D G r) (ceval_in D G r)) bs))
                                 (map snd (map (map_prod (ceval G r) (ceval G r)) bs))"
    using ECase.IH(2) by (auto intro!: list_all2_map_same simp: snds.simps)
  have DD: "srel ole (case map_option (ceval_in D G r) d of None \<Rightarrow> {Some CNull} | Some A \<Rightarrow> A)
                     (case map_option (ceval G r) d of None \<Rightarrow> {Some CNull} | Some A \<Rightarrow> A)"
    using ECase.IH(3) by (cases d) (auto simp: srel_ole_refl)
  show ?case
    by (simp only: ceval_in.simps)
       (rule srel_image[OF srel_times[OF srel_times[OF srel_seqS[OF L1] srel_seqS[OF L2]] DD]],
        auto intro!: ole_c_case list_all2_zip_rel)
next
  case (EListComp x l w p)
  have INNER: "srel ole
     (case lv of CNull \<Rightarrow> {Some CNull}
      | CList vs \<Rightarrow> (\<lambda>(ws, ps). map_option CList (c_comp_o (zip ws ps))) `
            (seqS (map (\<lambda>v. wdefS (map_option (ceval_in D G (r(x \<mapsto> v))) w)) vs) \<times>
             seqS (map (\<lambda>v. pdefS v (map_option (ceval_in D G (r(x \<mapsto> v))) p)) vs))
      | _ \<Rightarrow> {None})
     (case lv of CNull \<Rightarrow> {Some CNull}
      | CList vs \<Rightarrow> (\<lambda>(ws, ps). map_option CList (c_comp_o (zip ws ps))) `
            (seqS (map (\<lambda>v. wdefS (map_option (ceval G (r(x \<mapsto> v))) w)) vs) \<times>
             seqS (map (\<lambda>v. pdefS v (map_option (ceval G (r(x \<mapsto> v))) p)) vs))
      | _ \<Rightarrow> {None})" for lv
  proof (cases lv)
    case (CList vs)
    have "list_all2 (srel ole) (map (\<lambda>v. wdefS (map_option (ceval_in D G (r(x \<mapsto> v))) w)) vs)
                               (map (\<lambda>v. wdefS (map_option (ceval G (r(x \<mapsto> v))) w)) vs)"
      using EListComp.IH(2) by (intro list_all2_map_same srel_wdefS) auto
    moreover have "list_all2 (srel ole) (map (\<lambda>v. pdefS v (map_option (ceval_in D G (r(x \<mapsto> v))) p)) vs)
                                        (map (\<lambda>v. pdefS v (map_option (ceval G (r(x \<mapsto> v))) p)) vs)"
      using EListComp.IH(3) by (intro list_all2_map_same srel_pdefS) auto
    ultimately show ?thesis
      using CList by simp
        (rule srel_image[OF srel_times[OF srel_seqS srel_seqS]], assumption+,
         auto intro!: ole_map ole_c_comp_o list_all2_zip_rel)
  qed (simp_all add: srel_ole_refl)
  have NE: "(case lv of CNull \<Rightarrow> {Some CNull}
      | CList vs \<Rightarrow> (\<lambda>(ws, ps). map_option CList (c_comp_o (zip ws ps))) `
            (seqS (map (\<lambda>v. wdefS (map_option (ceval G (r(x \<mapsto> v))) w)) vs) \<times>
             seqS (map (\<lambda>v. pdefS v (map_option (ceval G (r(x \<mapsto> v))) p)) vs))
      | _ \<Rightarrow> {None}) \<noteq> {}" for lv
    by (cases lv) (auto intro!: seqS_map_ne)
  show ?case by (simp only: ceval_in.simps) (rule srel_bindS[OF EListComp.IH(1) INNER NE])
next
  case (EQuant q x l w)
  have INNER: "srel ole
     (case lv of CNull \<Rightarrow> {Some CNull}
      | CList vs \<Rightarrow> (\<lambda>os. Option.bind (those os) (c_quant q)) ` seqS (map (\<lambda>v. ceval_in D G (r(x \<mapsto> v)) w) vs)
      | _ \<Rightarrow> {None})
     (case lv of CNull \<Rightarrow> {Some CNull}
      | CList vs \<Rightarrow> (\<lambda>os. Option.bind (those os) (c_quant q)) ` seqS (map (\<lambda>v. ceval G (r(x \<mapsto> v)) w) vs)
      | _ \<Rightarrow> {None})" for lv
  proof (cases lv)
    case (CList vs)
    have "list_all2 (srel ole) (map (\<lambda>v. ceval_in D G (r(x \<mapsto> v)) w) vs) (map (\<lambda>v. ceval G (r(x \<mapsto> v)) w) vs)"
      using EQuant.IH(2) by (intro list_all2_map_same)
    then show ?thesis
      using CList by simp (rule srel_image[OF srel_seqS], assumption, intro ole_bind ole_those, simp_all)
  qed (simp_all add: srel_ole_refl)
  have NE: "(case lv of CNull \<Rightarrow> {Some CNull}
      | CList vs \<Rightarrow> (\<lambda>os. Option.bind (those os) (c_quant q)) ` seqS (map (\<lambda>v. ceval G (r(x \<mapsto> v)) w) vs)
      | _ \<Rightarrow> {None}) \<noteq> {}" for lv
    by (cases lv) (auto intro!: seqS_map_ne simp: ceval_in_ne)
  show ?case by (simp only: ceval_in.simps) (rule srel_bindS[OF EQuant.IH(1) INNER NE])
next
  case (EReduce a i x l e)
  have INNER: "srel ole
     (case lv of CNull \<Rightarrow> {Some CNull}
      | CList vs \<Rightarrow> c_reduce_s (\<lambda>acc v. ceval_in D G (r(a \<mapsto> acc, x \<mapsto> v)) e) a0 vs | _ \<Rightarrow> {None})
     (case lv of CNull \<Rightarrow> {Some CNull}
      | CList vs \<Rightarrow> c_reduce_s (\<lambda>acc v. ceval G (r(a \<mapsto> acc, x \<mapsto> v)) e) a0 vs | _ \<Rightarrow> {None})" for lv a0
    by (cases lv) (auto intro!: srel_c_reduce_s EReduce.IH(3) simp: srel_ole_refl ceval_in_ne)
  have NE1: "(case lv of CNull \<Rightarrow> {Some CNull}
      | CList vs \<Rightarrow> c_reduce_s (\<lambda>acc v. ceval G (r(a \<mapsto> acc, x \<mapsto> v)) e) a0 vs | _ \<Rightarrow> {None}) \<noteq> {}" for lv a0
    by (cases lv) (auto intro!: c_reduce_s_ne simp: ceval_in_ne)
  have NE2: "bindS (ceval G r l) (\<lambda>lv. case lv of CNull \<Rightarrow> {Some CNull}
      | CList vs \<Rightarrow> c_reduce_s (\<lambda>acc v. ceval G (r(a \<mapsto> acc, x \<mapsto> v)) e) a0 vs | _ \<Rightarrow> {None}) \<noteq> {}" for a0
    by (rule bindS_ne[OF ceval_in_ne NE1])
  show ?case
    by (simp only: ceval_in.simps) (rule srel_bindS[OF EReduce.IH(1) srel_bindS[OF EReduce.IH(2) INNER NE1] NE2])
next
  case (EPatComp p w e)
  let ?ms = "matches G r [p]"
  have L1: "list_all2 (srel ole) (map (\<lambda>r'. wdefS (map_option (ceval_in D G r') w)) ?ms)
                                 (map (\<lambda>r'. wdefS (map_option (ceval G r') w)) ?ms)"
    using EPatComp.IH(1) by (intro list_all2_map_same srel_wdefS) auto
  have L2: "list_all2 (srel ole) (map (\<lambda>r'. ceval_in D G r' e) ?ms) (map (\<lambda>r'. ceval G r' e) ?ms)"
    using EPatComp.IH(2) by (intro list_all2_map_same)
  have NE: "(\<lambda>ys'. Some (CList ys')) ` perms (mset ys) \<noteq> {}" for ys
    by (simp add: perms_ne)
  show ?case
    by (simp only: ceval_in.simps)
       (auto intro!: srel_bindS[OF srel_comp[OF L1 L2] _ NE] simp: srel_ole_refl)
qed

lemma ceval_refinesD: "Some v \<in> ceval_in D G r e \<Longrightarrow> Some v \<in> ceval G r e"
  using ceval_refines[of D G r e] by (auto simp: srel_def)

subsection \<open>Clauses and queries\<close>

lemma cwhere_refines: "srel ole (cwhere_in D G w r) (cwhere G w r)"
  by (cases w) (auto simp: cwhere_in_def srel_ole_refl
                     intro!: srel_image[OF ceval_refines] split: option.splits cval.splits)

lemma match_refines: "srel ole (match_clause_in D G opt ps w T) (match_clause G opt ps w T)"
  unfolding match_clause_in_def
  by (intro srel_mbindS) (auto simp: srel_ole_refl intro!: srel_image[OF srel_filterS[OF cwhere_refines]] ole_map)

lemma proj_row_refines: "srel ole (proj_row_in D G its r) (proj_row G its r)"
proof (induction its)
  case (Cons it its)
  then show ?case
    by (cases it) (auto simp: srel_ole_refl intro!: srel_image[OF srel_times[OF ceval_refines]]
                        split: option.splits)
qed (simp add: srel_ole_refl)

lemma agg_inner_ne:
  "bindS {u} (\<lambda>vals. (\<lambda>c. dchk D (Some c)) `
     (case f of ACount \<Rightarrow> {CInt (int (size vals))} | ACollect \<Rightarrow> CList ` perms vals)) \<noteq> {}"
  by (intro bindS_ne) (auto simp: perms_ne split: agg.split)

lemma srel_eq_refl: "srel (=) A A"
  by (rule srel_refl) simp

lemma agg_value_refines: "srel ole (agg_value_in D G grp f d e) (agg_value G grp f d e)"
  unfolding agg_value_in_def
  apply (rule srel_bindS[OF srel_mmapS[OF ceval_refines]])
   apply (simp only: bindS_insert bindS_empty Un_empty_right dchk_exact split: option.split)
   apply (auto simp: srel_ole_refl intro!: srel_image[OF srel_eq_refl] ole_dchk)[1]
  apply (rule agg_inner_ne)
  done

lemma agg_row_refines: "srel ole (agg_row_in D G grp its m) (agg_row G grp its m)"
proof (induction its arbitrary: m)
  case (Cons it its)
  show ?case
  proof (cases it)
    case (IExpr e a)
    then show ?thesis using Cons.IH by simp
  next
    case (IAgg f d e a)
    then show ?thesis
      by (simp only: agg_row_in.simps) (rule srel_bindS[OF agg_value_refines Cons.IH agg_row_in_ne])
  next
    case (ICountStar a)
    then show ?thesis
      by (simp only: agg_row_in.simps dchk_exact)
         (rule srel_bindS[OF _ Cons.IH agg_row_in_ne], rule srel_single, rule ole_dchk, rule ole_refl)
  qed
qed (simp add: srel_ole_refl)

lemma aggregate_refines: "srel ole (aggregate_in D G is T) (aggregate G is T)"
  unfolding aggregate_in_def
  apply (rule srel_bindS[OF srel_mmapS[OF srel_image[OF proj_row_refines]]])
    apply (erule ole_map)
   apply (simp only: Let_def)
   apply (auto simp: srel_ole_refl intro!: srel_mmapS agg_row_refines srel_image[OF agg_row_refines] ole_map)[1]
  apply (auto simp: Let_def intro!: mmapS_ne agg_row_in_ne)
  done

lemma project_refines: "srel ole (project_in D G d is T) (project G d is T)"
  unfolding project_in_def
  by (rule srel_bindS) (auto simp: srel_ole_refl intro!: aggregate_refines srel_mmapS proj_row_refines)

lemma unwind_refines: "srel ole (unwind_in D G e x T) (unwind G e x T)"
  unfolding unwind_in_def
  by (intro srel_mbindS srel_image[OF ceval_refines]) (auto simp: ole_def split: option.splits cval.splits)

lemma clause_refines: "srel ole (clause_sem_in D G c T) (clause_sem G c T)"
  by (cases c) (auto simp: match_refines unwind_refines filterS_ne cwhere_in_ne
                     intro!: srel_bindS[OF project_refines] srel_filterS cwhere_refines)

lemma clauses_refines: "srel ole (clauses_sem_in D G cs T) (clauses_sem G cs T)"
proof (induction cs arbitrary: T)
  case (Cons c cs)
  then show ?case
    by (simp only: clauses_sem_in.simps) (rule srel_bindS[OF clause_refines Cons.IH clauses_sem_in_ne])
qed (simp add: srel_ole_refl)

theorem run_query_refines: "srel ole (run_query_in D G q) (run_query G q)"
  by (cases q) (auto simp: srel_ole_refl intro!: srel_bindS[OF clauses_refines project_refines project_in_ne])

corollary run_query_refinesD: "Some T \<in> run_query_in D G q \<Longrightarrow> Some T \<in> run_query G q"
  using run_query_refines[of D G q] by (auto simp: srel_def)

end
