theory QueryCorrectness
  imports Correctness QueryWellFormed CypherRefinement
begin

section \<open>Correctness of the validation query\<close>

text \<open>
  The validation query of an invariant, run with the clause semantics of
  Cypher (tables of records, OPTIONAL MATCH, WITH with aggregation, WHERE,
  RETURN DISTINCT), returns exactly one row \<open>{violation: id}\<close> for each
  object that violates the invariant on the object model, and nothing else.
  The semantics is nondeterministic (\<open>collect\<close> and pattern comprehensions
  may enumerate in any order, independently at every place); the theorem
  says that every outcome is this table: \<open>run_query G q = {Some expected}\<close>.
\<close>

subsection \<open>Auxiliary facts\<close>

lemma typeof_ext_classes:
  "typeof M C \<Gamma> e = Some T \<Longrightarrow> set (ext_classes e) \<subseteq> set (class_names M)"
proof (induction e arbitrary: \<Gamma> T)
  case (OIf c t f)
  then show ?case by (auto split: option.splits otype.splits stype.splits ptype.splits)
qed (auto split: option.splits if_splits otype.splits stype.splits)

lemma filter_mset_all: "(\<And>x. x \<in># A \<Longrightarrow> P x) \<Longrightarrow> filter_mset P A = A"
  by (induction A rule: multiset_induct) auto

lemma label_instance:
  assumes REP: "represents \<Sigma> M \<sigma> \<gamma> G" and SC: "state_conforms M \<sigma>"
      and OB: "ob \<in> set (obj_ids \<sigma>)" and C: "C \<in> set (class_names M)"
  shows "(rs_label \<Sigma> C \<in> pg_labels G (\<gamma> ob)) = is_instance M \<sigma> ob C"
proof -
  obtain c where IN: "(ob, c) \<in> set (st_objects \<sigma>)" using OB by (auto simp: obj_ids_def)
  have "class_of \<sigma> ob = Some c" using in_objects_class_of[OF state_conforms_distinct[OF SC] IN] .
  then have "is_instance M \<sigma> ob C = subclass_of M c C" by (simp add: is_instance_def)
  moreover have "(rs_label \<Sigma> C \<in> pg_labels G (\<gamma> ob)) = subclass_of M c C"
    using REP IN C unfolding represents_def by fastforce
  ultimately show ?thesis by simp
qed

lemma mset_nodes: "represents \<Sigma> M \<sigma> \<gamma> G \<Longrightarrow> mset (pg_nodes G) = image_mset \<gamma> (mset (obj_ids \<sigma>))"
  by (simp add: represents_def)

text \<open>Nodes carrying a label, as a multiset over objects.\<close>

lemma label_nodes:
  assumes REP: "represents \<Sigma> M \<sigma> \<gamma> G" and SC: "state_conforms M \<sigma>"
      and C: "C \<in> set (class_names M)"
  shows "mset (map f (filter (\<lambda>n. rs_label \<Sigma> C \<in> pg_labels G n) (pg_nodes G))) =
         image_mset (f \<circ> \<gamma>) (filter_mset (\<lambda>ob. is_instance M \<sigma> ob C) (mset (obj_ids \<sigma>)))"
proof -
  have "mset (map f (filter (\<lambda>n. rs_label \<Sigma> C \<in> pg_labels G n) (pg_nodes G))) =
        image_mset f (filter_mset (\<lambda>n. rs_label \<Sigma> C \<in> pg_labels G n) (image_mset \<gamma> (mset (obj_ids \<sigma>))))"
    using mset_nodes[OF REP] by simp
  also have "\<dots> = image_mset (f \<circ> \<gamma>) (filter_mset (\<lambda>ob. rs_label \<Sigma> C \<in> pg_labels G (\<gamma> ob)) (mset (obj_ids \<sigma>)))"
    by (simp only: image_mset_filter_mset_swap[symmetric] multiset.map_comp)
  also have "\<dots> = image_mset (f \<circ> \<gamma>) (filter_mset (\<lambda>ob. is_instance M \<sigma> ob C) (mset (obj_ids \<sigma>)))"
    using label_instance[OF REP SC _ C] by (auto intro!: arg_cong[where f = "image_mset _"] filter_mset_cong)
  finally show ?thesis .
qed

subsection \<open>Deterministic bag operations\<close>

lemma choicesD:
  "Z \<in> choices f A \<Longrightarrow> image_mset fst Z = A"
  "Z \<in> choices f A \<Longrightarrow> z \<in># Z \<Longrightarrow> snd z \<in> f (fst z)"
  by (auto simp: choices_def)

lemma choices_fst: "Z \<in> choices f A \<Longrightarrow> z \<in># Z \<Longrightarrow> fst z \<in># A"
proof -
  assume Z: "Z \<in> choices f A" and z: "z \<in># Z"
  have "fst z \<in># image_mset fst Z" using z by simp
  then show "fst z \<in># A" using choicesD(1)[OF Z] by simp
qed

lemma mmapS_det:
  assumes "\<And>x. x \<in># A \<Longrightarrow> f x = {Some (h x)}"
  shows "mmapS f A = {Some (image_mset h A)}"
proof (rule allv_eq_single)
  show "allv (mmapS f A) (\<lambda>B. B = image_mset h A)"
    unfolding mmapS_def allv_image_iff
  proof
    fix Z assume Z: "Z \<in> choices f A"
    have S: "snd z = Some (h (fst z))" if "z \<in># Z" for z
      using choicesD(2)[OF Z that] assms[OF choices_fst[OF Z that]] by simp
    have "image_mset (the \<circ> snd) Z = image_mset (h \<circ> fst) Z"
      by (rule image_mset_cong) (simp add: S)
    also have "\<dots> = image_mset h A" using choicesD(1)[OF Z] by (metis multiset.map_comp)
    finally show "\<exists>y. (if all_some Z then Some (image_mset (the \<circ> snd) Z) else None) = Some y \<and>
                      y = image_mset h A"
      using S by (auto simp: all_some_def)
  qed
  show "mmapS f A \<noteq> {}" by (rule mmapS_ne) (simp add: assms)
qed

lemma mmapS_det_image:
  assumes "\<And>y. y \<in># Y \<Longrightarrow> f (g y) = {Some (h y)}"
  shows "mmapS f (image_mset g Y) = {Some (image_mset h Y)}"
proof -
  let ?h = "\<lambda>x. THE z. f x = {Some z}"
  have "mmapS f (image_mset g Y) = {Some (image_mset ?h (image_mset g Y))}"
    by (rule mmapS_det) (auto simp: assms)
  also have "image_mset ?h (image_mset g Y) = image_mset h Y"
    unfolding multiset.map_comp by (rule image_mset_cong) (simp add: assms)
  finally show ?thesis .
qed

lemma filterS_det:
  assumes "\<And>x. x \<in># A \<Longrightarrow> P x = {Some (Q x)}"
  shows "filterS P A = {Some (filter_mset Q A)}"
proof (rule allv_eq_single)
  show "allv (filterS P A) (\<lambda>B. B = filter_mset Q A)"
    unfolding filterS_def allv_image_iff
  proof
    fix Z assume Z: "Z \<in> choices P A"
    have S: "snd z = Some (Q (fst z))" if "z \<in># Z" for z
      using choicesD(2)[OF Z that] assms[OF choices_fst[OF Z that]] by simp
    have "filter_mset (\<lambda>z. snd z = Some True) Z = filter_mset (\<lambda>z. Q (fst z)) Z"
      by (rule filter_mset_cong[OF refl]) (simp add: S)
    then have "image_mset fst (filter_mset (\<lambda>z. snd z = Some True) Z) = filter_mset Q A"
      using image_mset_filter_mset_swap[of fst Q Z] choicesD(1)[OF Z] by simp
    then show "\<exists>y. (if all_some Z then Some (image_mset fst (filter_mset (\<lambda>z. snd z = Some True) Z)) else None) =
                   Some y \<and> y = filter_mset Q A"
      using S by (auto simp: all_some_def)
  qed
  show "filterS P A \<noteq> {}" by (rule filterS_ne) (simp add: assms)
qed

lemma filterS_det_image:
  assumes "\<And>y. y \<in># Y \<Longrightarrow> P (g y) = {Some (Q y)}"
  shows "filterS P (image_mset g Y) = {Some (image_mset g (filter_mset Q Y))}"
proof -
  let ?Q = "\<lambda>x. THE b. P x = {Some b}"
  have "filterS P (image_mset g Y) = {Some (filter_mset ?Q (image_mset g Y))}"
    by (rule filterS_det) (auto simp: assms)
  also have "filter_mset ?Q (image_mset g Y) = image_mset g (filter_mset (\<lambda>y. ?Q (g y)) Y)"
    by (rule image_mset_filter_mset_swap[symmetric])
  also have "filter_mset (\<lambda>y. ?Q (g y)) Y = filter_mset Q Y"
    by (rule filter_mset_cong[OF refl]) (simp add: assms)
  finally show ?thesis .
qed

lemma cwhere_None[simp]: "cwhere_in D G None r = {Some True}"
  by (simp add: cwhere_in_def)

lemma filterS_true: "filterS (cwhere_in D G None) A = {Some A}"
  using filterS_det[of A "cwhere_in D G None" "\<lambda>_. True"] by simp

subsection \<open>The extent variables\<close>

definition ext_nodes :: "rep_spec \<Rightarrow> pgraph \<Rightarrow> cname \<Rightarrow> nat list" where
  "ext_nodes \<Sigma> G C = filter (\<lambda>n. rs_label \<Sigma> C \<in> pg_labels G n) (pg_nodes G)"

text \<open>A record built by the preamble binds the extent variable of every class
  to some enumeration of the nodes with its label (which one is up to Cypher),
  and nothing else.\<close>

definition ext_ok :: "rep_spec \<Rightarrow> pgraph \<Rightarrow> cname list \<Rightarrow> crecord \<Rightarrow> bool" where
  "ext_ok \<Sigma> G Ds r \<longleftrightarrow> dom r = extv ` set Ds \<and>
     (\<forall>D\<in>set Ds. \<exists>ys. r (extv D) = Some (CList ys) \<and> mset ys = mset (map CNode (ext_nodes \<Sigma> G D)))"

lemma ext_ok_None: "ext_ok \<Sigma> G Ds r \<Longrightarrow> x \<notin> extv ` set Ds \<Longrightarrow> r x = None"
  unfolding ext_ok_def by (metis domIff)

lemma ext_ok_gen:
  assumes "ext_ok \<Sigma> G Ds r"
  shows "r gO = None" "r gT = None" "r selfv = None"
  by (rule ext_ok_None[OF assms]; auto simp: extv_def)+

lemma ext_ok_nil[simp]: "ext_ok \<Sigma> G [] r \<longleftrightarrow> r = Map.empty"
  by (auto simp: ext_ok_def)

lemma ext_ok_snoc:
  assumes "ext_ok \<Sigma> G prev r" "C \<notin> set prev" "mset ys = mset (map CNode (ext_nodes \<Sigma> G C))"
  shows "ext_ok \<Sigma> G (prev @ [C]) (r(extv C \<mapsto> CList ys))"
  using assms by (auto simp: ext_ok_def)

lemma map_of_dom:
  assumes "dom r = extv ` set Ds"
  shows "map_of (map (\<lambda>D. (extv D, the (r (extv D)))) Ds) = r"
proof -
  have "map (\<lambda>D. (extv D, the (r (extv D)))) Ds = map (\<lambda>k. (k, the (r k))) (map extv Ds)" by simp
  then have "map_of (map (\<lambda>D. (extv D, the (r (extv D)))) Ds) = (Some \<circ> (\<lambda>k. the (r k))) |` set (map extv Ds)"
    by (simp only: map_of_map_restrict)
  also have "\<dots> = r"
  proof (rule ext)
    fix x
    show "((Some \<circ> (\<lambda>k. the (r k))) |` set (map extv Ds)) x = r x"
    proof (cases "x \<in> extv ` set Ds")
      case True
      then have "x \<in> dom r" using assms by simp
      then obtain c where "r x = Some c" by blast
      then show ?thesis using True by (simp add: restrict_map_def)
    next
      case False
      then have "x \<notin> dom r" using assms by simp
      then have "r x = None" by (meson domIff)
      then show ?thesis using False by (simp add: restrict_map_def)
    qed
  qed
  finally show ?thesis .
qed

lemma ext_ok_rel:
  assumes REP: "represents \<Sigma> M \<sigma> \<gamma> G" and SC: "state_conforms M \<sigma>"
      and EO: "ext_ok \<Sigma> G Ds r" and CD: "C \<in> set Ds" and C: "C \<in> set (class_names M)"
  shows "\<exists>ys. r (extv C) = Some (CList ys) \<and> mrel \<gamma> (set (obj_ids \<sigma>)) (extent M \<sigma> C) ys"
proof -
  let ?Ob = "set (obj_ids \<sigma>)"
  let ?X = "filter_mset (\<lambda>ob. is_instance M \<sigma> ob C) (mset (obj_ids \<sigma>))"
  obtain ys where Y: "r (extv C) = Some (CList ys)" "mset ys = mset (map CNode (ext_nodes \<Sigma> G C))"
    using EO CD by (auto simp: ext_ok_def)
  have L: "mset (map CNode (ext_nodes \<Sigma> G C)) = image_mset (CNode \<circ> \<gamma>) ?X"
    unfolding ext_nodes_def by (rule label_nodes[OF REP SC C])
  have D: "distinct (obj_ids \<sigma>)" by (rule state_conforms_distinct[OF SC])
  have EXT: "extent M \<sigma> C = image_mset SObjV ?X"
  proof -
    have "extent M \<sigma> C = image_mset (SObjV \<circ> fst) (filter_mset (\<lambda>(ob, c). subclass_of M c C) (mset (st_objects \<sigma>)))"
      by (simp add: extent_def)
    also have "\<dots> = image_mset (SObjV \<circ> fst) (filter_mset (\<lambda>p. is_instance M \<sigma> (fst p) C) (mset (st_objects \<sigma>)))"
      using in_objects_class_of[OF D]
      by (auto simp: is_instance_def intro!: arg_cong[where f = "image_mset _"] filter_mset_cong)
    also have "\<dots> = image_mset SObjV ?X"
      by (simp add: obj_ids_def image_mset_filter_mset_swap[symmetric] multiset.map_comp comp_def)
    finally show ?thesis .
  qed
  obtain xs where XS: "mset xs = ?X" using ex_mset by blast
  have SUB: "set xs \<subseteq> ?Ob" using arg_cong[OF XS, of set_mset] by auto
  have "list_all2 (svrel \<gamma> ?Ob) (map SObjV xs) (map (CNode \<circ> \<gamma>) xs)"
    using SUB by (auto simp: list_all2_conv_all_nth)
  then have "mrel \<gamma> ?Ob (extent M \<sigma> C) (map (CNode \<circ> \<gamma>) xs)"
    unfolding mrel_def EXT using XS by (intro exI[of _ "map SObjV xs"]) simp
  moreover have "mset ys = mset (map (CNode \<circ> \<gamma>) xs)" using Y(2) L XS by simp
  ultimately show ?thesis using mrel_perm Y(1) by blast
qed

subsection \<open>Matching a single labelled node\<close>

lemma match_label_one:
  assumes RV: "r v = None"
  shows "matches G r [PPat (NPat (Some v) [l]) []] =
         map (\<lambda>n. r(v \<mapsto> CNode n)) (filter (\<lambda>n. l \<in> pg_labels G n) (pg_nodes G))"
proof -
  have "match_path G (r, []) (PPat (NPat (Some v) [l]) []) =
        concat (map (\<lambda>n. if l \<in> pg_labels G n then [(r(v \<mapsto> CNode n), [])] else []) (pg_nodes G))"
    apply (simp only: match_path.simps)
    apply (intro arg_cong[where f = concat] map_cong refl)
    apply (auto simp: var_ok_def bindo_def RV)
    done
  then show ?thesis
    unfolding matches_def by (simp add: concat_map_singleton_if comp_def)
qed

subsection \<open>The preamble\<close>

lemma proj_keys:
  "(\<forall>D\<in>set Ds. r (extv D) = Some (g D)) \<Longrightarrow>
   proj_row G (map (\<lambda>D. IExpr (EVar (extv D)) (extv D)) Ds) r = {Some (map_of (map (\<lambda>D. (extv D, g D)) Ds))}"
  by (induction Ds) auto

lemma agg_row_skip:
  "agg_row_in D G grp (map (\<lambda>D. IExpr (f D) (h D)) Ds @ rest) m = agg_row_in D G grp rest m"
  by (induction Ds) auto

lemma preamble_step:
  fixes \<Sigma> :: rep_spec and G :: pgraph and prev :: "cname list" and C :: cname
  assumes CP: "C \<notin> set prev" and EO: "ext_ok \<Sigma> G prev r"
  defines "L \<equiv> ext_nodes \<Sigma> G C"
  defines "T1 \<equiv> (if L = [] then {#r(gO \<mapsto> CNull)#} else mset (map (\<lambda>n. r(gO \<mapsto> CNode n)) L))"
  shows "clause_sem G (CMatch True [PPat (NPat (Some gO) [rs_label \<Sigma> C]) []] None) {#r#} = {Some T1}"
    and "allv (clause_sem G (CWith False (map (\<lambda>D. IExpr (EVar (extv D)) (extv D)) prev @
                                         [IAgg ACollect False (EVar gO) (extv C)]) None) T1)
              (\<lambda>T. \<exists>r'. T = {#r'#} \<and> ext_ok \<Sigma> G (prev @ [C]) r')"
proof -
  let ?ps = "[PPat (NPat (Some gO) [rs_label \<Sigma> C]) []]"
  let ?items = "map (\<lambda>D. IExpr (EVar (extv D)) (extv D)) prev @ [IAgg ACollect False (EVar gO) (extv C)]"
  have RO: "r gO = None" by (rule ext_ok_gen(1)[OF EO])
  have DR: "dom r = extv ` set prev" using EO by (simp add: ext_ok_def)
  have M: "matches G r ?ps = map (\<lambda>n. r(gO \<mapsto> CNode n)) L"
    unfolding L_def ext_nodes_def by (rule match_label_one[where r = r and v = gO, OF RO])
  have NE: "null_ext r ?ps = r(gO \<mapsto> CNull)"
    by (rule ext) (simp add: null_ext_def opt_set_def RO)
  have KO: "list_all (pat_kinds_ok r) ?ps" by (simp add: bound_kind_def RO)
  show "clause_sem G (CMatch True ?ps None) {#r#} = {Some T1}"
    by (simp only: clause_sem_in.simps match_clause_in_def mbindS_single KO if_True filterS_true)
       (simp add: M NE T1_def)
  \<comment> \<open>the WITH clause\<close>
  have T1_form: "\<exists>c. x = r(gO \<mapsto> c)" if "x \<in># T1" for x using that by (auto simp: T1_def split: if_splits)
  have KI: "key_items ?items = map (\<lambda>D. IExpr (EVar (extv D)) (extv D)) prev"
    by (simp add: key_items_def filter_map comp_def)
  have KEY: "proj_row G (key_items ?items) x = {Some r}" if XT: "x \<in># T1" for x
  proof -
    obtain c where X: "x = r(gO \<mapsto> c)" using T1_form[OF XT] ..
    have "\<forall>D\<in>set prev. x (extv D) = Some (the (r (extv D)))"
    proof
      fix D assume "D \<in> set prev"
      then have "extv D \<in> dom r" using DR by simp
      then obtain c' where "r (extv D) = Some c'" by blast
      then show "x (extv D) = Some (the (r (extv D)))" using X by simp
    qed
    then show ?thesis unfolding KI by (simp only: proj_keys map_of_dom[OF DR])
  qed
  have KT: "mmapS (\<lambda>x. map_option (\<lambda>k. (k, x)) ` proj_row G (key_items ?items) x) T1 =
            {Some (image_mset (\<lambda>x. (r, x)) T1)}"
    by (rule mmapS_det) (simp add: KEY)
  have T1NE: "T1 \<noteq> {#}" by (simp add: T1_def)
  have KEYS: "(if key_items ?items = [] then {Map.empty} else set_mset (image_mset fst (image_mset (\<lambda>x. (r, x)) T1)))
              = {r}"
  proof (cases "prev = []")
    case True
    then show ?thesis using DR by (simp add: key_items_def)
  next
    case False
    then show ?thesis using T1NE by (auto simp: KI image_image image_constant_conv)
  qed
  have GRP: "image_mset snd (filter_mset (\<lambda>p. fst p = r) (image_mset (\<lambda>x. (r, x)) T1)) = T1"
    by (subst filter_mset_all) (auto simp: multiset.map_comp comp_def)
  have VALS: "mmapS (\<lambda>x. ceval G x (EVar gO)) T1 = {Some (image_mset (\<lambda>x. the (x gO)) T1)}"
    by (rule mmapS_det) (use T1_form in fastforce)
  have FV: "filter_mset (\<lambda>v. v \<noteq> CNull) (image_mset (\<lambda>x. the (x gO)) T1) = mset (map CNode L)"
  proof (cases "L = []")
    case True
    then show ?thesis by (simp add: T1_def)
  next
    case False
    then have "image_mset (\<lambda>x. the (x gO)) T1 = mset (map CNode L)"
      by (simp add: T1_def multiset.map_comp comp_def)
    then show ?thesis by (subst filter_mset_all) auto
  qed
  have AGG: "allv (agg_value G T1 ACollect False (EVar gO)) (\<lambda>v. \<exists>ys. v = CList ys \<and> mset ys = mset (map CNode L))"
    unfolding agg_value_in_def VALS by (simp add: FV)
  have AR: "allv (agg_row G T1 ?items r) (\<lambda>m. \<exists>ys. m = r(extv C \<mapsto> CList ys) \<and> mset ys = mset (map CNode L))"
    unfolding agg_row_skip agg_row_in.simps
    by (rule allv_bindS[OF AGG]) auto
  have AGGR: "allv (aggregate G ?items T1) (\<lambda>T. \<exists>r'. T = {#r'#} \<and> ext_ok \<Sigma> G (prev @ [C]) r')"
  proof -
    have "aggregate G ?items T1 = map_option (\<lambda>y. {#y#}) ` agg_row G T1 ?items r"
      unfolding aggregate_in_def KT bindS_insert bindS_empty option.case Un_empty_right Let_def KEYS
      using GRP by simp
    also have "allv \<dots> (\<lambda>T. \<exists>r'. T = {#r'#} \<and> ext_ok \<Sigma> G (prev @ [C]) r')"
    proof (rule allv_image[OF AR])
      fix m assume "\<exists>ys. m = r(extv C \<mapsto> CList ys) \<and> mset ys = mset (map CNode L)"
      then obtain ys where "m = r(extv C \<mapsto> CList ys)" "mset ys = mset (map CNode (ext_nodes \<Sigma> G C))"
        unfolding L_def by blast
      then show "\<exists>y. map_option (\<lambda>y. {#y#}) (Some m) = Some y \<and> (\<exists>r'. y = {#r'#} \<and> ext_ok \<Sigma> G (prev @ [C]) r')"
        using ext_ok_snoc[OF EO CP] by auto
    qed
    finally show ?thesis .
  qed
  have LE: "list_ex is_agg ?items" by (simp add: list_ex_iff)
  have PR: "allv (project G False ?items T1) (\<lambda>T. \<exists>r'. T = {#r'#} \<and> ext_ok \<Sigma> G (prev @ [C]) r')"
    unfolding project_in_def by (simp only: LE if_True if_False) (rule allv_bindS[OF AGGR], simp)
  show "allv (clause_sem G (CWith False ?items None) T1) (\<lambda>T. \<exists>r'. T = {#r'#} \<and> ext_ok \<Sigma> G (prev @ [C]) r')"
    unfolding clause_sem_in.simps by (rule allv_bindS[OF PR]) (simp add: filterS_true)
qed

lemma preamble_sem:
  "distinct (prev @ Cs) \<Longrightarrow> ext_ok \<Sigma> G prev r \<Longrightarrow>
   (\<And>r'. ext_ok \<Sigma> G (prev @ Cs) r' \<Longrightarrow> allv (clauses_sem G rest {#r'#}) P) \<Longrightarrow>
   allv (clauses_sem G (preamble \<Sigma> prev Cs @ rest) {#r#}) P"
proof (induction Cs arbitrary: prev r)
  case Nil
  then show ?case by simp
next
  case (Cons C Cs)
  have CP: "C \<notin> set prev" and D: "distinct ((prev @ [C]) @ Cs)" using Cons.prems(1) by auto
  note S = preamble_step[OF CP Cons.prems(2)]
  have H: "allv (clauses_sem G (preamble \<Sigma> (prev @ [C]) Cs @ rest) {#r'#}) P"
    if "ext_ok \<Sigma> G (prev @ [C]) r'" for r'
    using Cons.IH[OF D that] Cons.prems(3) by simp
  show ?case
  proof (simp only: preamble.simps append.simps clauses_sem_in.simps S(1) bindS_insert bindS_empty
                    option.case Un_empty_right, rule allv_bindS[OF S(2)])
    fix T assume "\<exists>r'. T = {#r'#} \<and> ext_ok \<Sigma> G (prev @ [C]) r'"
    then obtain r' where "T = {#r'#}" "ext_ok \<Sigma> G (prev @ [C]) r'" by blast
    then show "allv (clauses_sem G (preamble \<Sigma> (prev @ [C]) Cs @ rest) T) P" using H by simp
  qed
qed

subsection \<open>The main theorem\<close>

text \<open>The rows \<open>{violation: id}\<close> are pairwise not equivalent, so RETURN
  DISTINCT is determined.\<close>

lemma no_ambiguous_ids[simp]: "\<not> ambiguous rec_sim ((\<lambda>ob. [violation_col \<mapsto> CStr ob]) ` A)"
proof
  assume "ambiguous rec_sim ((\<lambda>ob. [violation_col \<mapsto> CStr ob]) ` A)"
  then obtain a b where NE: "[violation_col \<mapsto> CStr a] \<noteq> [violation_col \<mapsto> CStr b]"
    and S: "rec_sim [violation_col \<mapsto> CStr a] [violation_col \<mapsto> CStr b]"
    unfolding ambiguous_def by blast
  have "rel_option c_sim (Some (CStr a)) (Some (CStr b))"
    using spec[OF S[unfolded rec_sim_def], of violation_col] by simp
  then have "a = b" by simp
  with NE show False by simp
qed

theorem query_correct:
  assumes WF: "model_wf M" and SC: "state_conforms M \<sigma>" and REP: "represents \<Sigma> M \<sigma> \<gamma> G"
      and WT: "inv_wf M I"
  shows "run_query G (violation_query \<Sigma> M I) =
         {Some (mset_set ((\<lambda>ob. [violation_col \<mapsto> CStr ob]) ` violations M \<sigma> I))}"
proof -
  let ?ctx = "inv_ctx I" and ?body = "inv_body I"
  let ?Cs = "remdups (ext_classes ?body)"
  let ?W = "ENot (coalesce_false (tr \<Sigma> M ?body))"
  let ?ps = "[PPat (NPat (Some selfv) [rs_label \<Sigma> ?ctx]) []]"
  let ?ok = "\<lambda>ob. oeval M \<sigma> ob Map.empty ?body \<noteq> OTrue"
  let ?NS = "filter_mset (\<lambda>ob. is_instance M \<sigma> ob ?ctx) (mset (obj_ids \<sigma>))"
  let ?F = "filter_mset ?ok ?NS"
  let ?items = "[IExpr (EProp (EVar selfv) (rs_id_key \<Sigma>)) violation_col]"
  let ?E = "mset_set ((\<lambda>ob. [violation_col \<mapsto> CStr ob]) ` violations M \<sigma> I)"
  have CTX: "?ctx \<in> set (class_names M)" using WT by (simp add: inv_wf_def)
  have CSM: "set ?Cs \<subseteq> set (class_names M)"
    using typeof_ext_classes WT by (fastforce simp: inv_wf_def)
  \<comment> \<open>the MATCH on the context class, for any record of the preamble\<close>
  have MATCH: "clause_sem G (CMatch False ?ps (Some ?W)) {#r0#} =
               {Some (image_mset (\<lambda>ob. r0(selfv \<mapsto> CNode (\<gamma> ob))) ?F)}"
    if EO: "ext_ok \<Sigma> G ?Cs r0" for r0
  proof -
    let ?g = "\<lambda>ob. r0(selfv \<mapsto> CNode (\<gamma> ob))"
    have RS: "r0 selfv = None" by (rule ext_ok_gen(3)[OF EO])
    have MS: "mset (matches G r0 ?ps) = image_mset ?g ?NS"
      using label_nodes[OF REP SC CTX, of "\<lambda>n. r0(selfv \<mapsto> CNode n)"]
      by (simp add: match_label_one[where r = r0 and v = selfv, OF RS] comp_def)
    have WH: "cwhere G (Some ?W) (?g ob) = {Some (?ok ob)}" if "ob \<in># ?NS" for ob
    proof -
      have INST: "is_instance M \<sigma> ob ?ctx" using that by simp
      have ENV: "env_ok M \<sigma> \<gamma> ?Cs ob Map.empty (?g ob)"
        unfolding env_ok_def
      proof (intro conjI ballI allI impI)
        fix C assume C: "C \<in> set ?Cs"
        then show "\<exists>ys. (?g ob) (extv C) = Some (CList ys) \<and> mrel \<gamma> (set (obj_ids \<sigma>)) (extent M \<sigma> C) ys"
          using ext_ok_rel[OF REP SC EO C] CSM by auto
      qed (use ext_ok_gen(2)[OF EO] in simp_all)
      show ?thesis
        using inv_condition_correct[OF WF SC REP WT INST _ ENV] by (simp add: cwhere_in_def)
    qed
    have KO: "list_all (pat_kinds_ok r0) ?ps" by (simp add: bound_kind_def RS)
    show ?thesis
      by (simp only: clause_sem_in.simps match_clause_in_def mbindS_single KO if_True MS
                     filterS_det_image[where g = "\<lambda>ob. r0(selfv \<mapsto> CNode (\<gamma> ob))" and Q = ?ok, OF WH]) simp
  qed
  \<comment> \<open>RETURN DISTINCT self.id AS violation\<close>
  have PROJ: "project G True ?items (image_mset (\<lambda>ob. r0(selfv \<mapsto> CNode (\<gamma> ob))) ?F) = {Some ?E}" for r0
  proof -
    have ROW: "proj_row G ?items (r0(selfv \<mapsto> CNode (\<gamma> ob))) = {Some [violation_col \<mapsto> CStr ob]}"
      if "ob \<in># ?F" for ob
    proof -
      have "ob \<in> set (obj_ids \<sigma>)" using that by simp
      then have "pg_nprops G (\<gamma> ob) (rs_id_key \<Sigma>) = Some (GStr ob)"
        using REP by (simp add: represents_def)
      then show ?thesis by (simp add: prop_c_def)
    qed
    have VS: "set_mset ?F = violations M \<sigma> I"
      by (auto simp: violations_def dest: is_instance_in_ids)
    have MM: "mmapS (proj_row G ?items) (image_mset (\<lambda>ob. r0(selfv \<mapsto> CNode (\<gamma> ob))) ?F) =
              {Some (image_mset (\<lambda>ob. [violation_col \<mapsto> CStr ob]) ?F)}"
      by (rule mmapS_det_image) (rule ROW)
    show ?thesis
      unfolding project_in_def MM using VS by (simp add: dedup_def)
  qed
  \<comment> \<open>the whole query\<close>
  have WFQ: "query_wf (violation_query \<Sigma> M I)" by (rule violation_query_wf[OF WT])
  have CL: "allv (clauses_sem G (preamble \<Sigma> [] ?Cs @ [CMatch False ?ps (Some ?W)]) {#Map.empty#})
                 (\<lambda>T. \<exists>r0. T = image_mset (\<lambda>ob. r0(selfv \<mapsto> CNode (\<gamma> ob))) ?F)"
    by (rule preamble_sem[where prev = "[]"]) (auto simp del: clause_sem_in.simps simp: MATCH)
  have "allv (run_query G (violation_query \<Sigma> M I)) (\<lambda>T. T = ?E)"
    using WFQ unfolding violation_query_def run_query_in.simps
    by (simp only: if_True) (rule allv_bindS[OF CL], auto simp: PROJ)
  then show ?thesis by (rule allv_eq_single) (rule run_query_in_ne)
qed

corollary compile_correct:
  assumes "model_wf M" "state_conforms M \<sigma>" "represents \<Sigma> M \<sigma> \<gamma> G"
      and "compile \<Sigma> M I = Some q"
  shows "run_query G q = {Some (mset_set ((\<lambda>ob. [violation_col \<mapsto> CStr ob]) ` violations M \<sigma> I))}"
  using assms query_correct by (auto simp: compile_def split: if_splits)

text \<open>End to end on the executable graph construction.\<close>

corollary compile_build_correct:
  assumes "model_wf M" "state_conforms M \<sigma>" "rep_wf \<Sigma> M"
      and "compile \<Sigma> M I = Some q"
  shows "run_query (build \<Sigma> M \<sigma>) q =
         {Some (mset_set ((\<lambda>ob. [violation_col \<mapsto> CStr ob]) ` violations M \<sigma> I))}"
  using compile_correct[OF assms(1,2) build_represents[OF assms(1,2,3)] assms(4)] .

subsection \<open>Neo4j's numbers\<close>

text \<open>
  With any numeric domain, in particular with Neo4j's 64-bit integers and
  doubles, every outcome of the validation query is either an error
  (overflow, a Float result that is not a double) or exactly the violations.
  It never returns a wrong answer.
\<close>

theorem query_sound:
  assumes "model_wf M" "state_conforms M \<sigma>" "represents \<Sigma> M \<sigma> \<gamma> G" "inv_wf M I"
  shows "run_query_in D G (violation_query \<Sigma> M I) \<subseteq>
           {None, Some (mset_set ((\<lambda>ob. [violation_col \<mapsto> CStr ob]) ` violations M \<sigma> I))}"
proof
  fix u assume U: "u \<in> run_query_in D G (violation_query \<Sigma> M I)"
  show "u \<in> {None, Some (mset_set ((\<lambda>ob. [violation_col \<mapsto> CStr ob]) ` violations M \<sigma> I))}"
  proof (cases u)
    case (Some T)
    then have "Some T \<in> run_query G (violation_query \<Sigma> M I)" using run_query_refinesD U by blast
    then show ?thesis using query_correct[OF assms] Some by simp
  qed simp
qed

corollary neo4j_query_sound:
  assumes "model_wf M" "state_conforms M \<sigma>" "represents \<Sigma> M \<sigma> \<gamma> G"
      and "compile \<Sigma> M I = Some q"
  shows "run_query_neo4j G q \<subseteq>
           {None, Some (mset_set ((\<lambda>ob. [violation_col \<mapsto> CStr ob]) ` violations M \<sigma> I))}"
  using assms query_sound[OF assms(1-3)] by (auto simp: compile_def split: if_splits)

end
