theory OclSemantics
  imports OclSyntax ObjectModel
begin

section \<open>OCL values\<close>

text \<open>
  The semantics is the USE profile of OCL 2.4 that the tool targets.  It is
  defined directly on the UML object model (\<open>ostate\<close>): attribute calls read
  slots, navigations read links, allInstances reads the objects of the
  state.  No graph, no representation specification and no compiler
  function occurs in this theory.

  Values are two-level, as the fragment has no nested collections: a
  non-collection value \<open>sval\<close> (including the single undefined value
  \<open>SUndef\<close>, i.e. OclInvalid/null of USE), or a collection \<open>VC k A\<close> whose
  elements form the multiset \<open>A\<close>.  Sets and bags are unordered, so a multiset
  is their exact mathematical meaning; a Set value never contains two equal
  elements (lemma \<open>set_value\<close> in the correctness theory is not needed: the
  semantics of every Set-producing construct preserves it on conforming
  states).
\<close>

datatype sval = SUndef | SBoolV bool | SIntV int | SRealV real | SStrV string | SObjV oid

datatype oval = VS sval | VC ckind "sval multiset"

abbreviation Undef :: oval where "Undef \<equiv> VS SUndef"
abbreviation OTrue :: oval where "OTrue \<equiv> VS (SBoolV True)"
abbreviation OFalse :: oval where "OFalse \<equiv> VS (SBoolV False)"

fun sval_of_pval :: "pval \<Rightarrow> sval" where
  "sval_of_pval (PBool b) = SBoolV b"
| "sval_of_pval (PInt i) = SIntV i"
| "sval_of_pval (PReal r) = SRealV r"
| "sval_of_pval (PString s) = SStrV s"

fun num_of :: "sval \<Rightarrow> real option" where
  "num_of (SIntV i) = Some (of_int i)"
| "num_of (SRealV r) = Some r"
| "num_of _ = None"

subsection \<open>Equality\<close>

text \<open>USE equality is total: the undefined value equals itself and no defined
  value; Integer and Real compare numerically; values of different kinds are
  different.  Set and Bag equality compare elements with this equality.\<close>

text \<open>Equality of single values (USE \<open>=\<close> on \<open>OclAny\<close>): numbers by value,
  objects by identity, so objects of unrelated classes are never equal.\<close>

fun oeq :: "sval \<Rightarrow> sval \<Rightarrow> bool" where
  "oeq SUndef SUndef = True"
| "oeq (SBoolV a) (SBoolV b) = (a = b)"
| "oeq (SIntV a) (SIntV b) = (a = b)"
| "oeq (SIntV a) (SRealV b) = (of_int a = b)"
| "oeq (SRealV a) (SIntV b) = (a = of_int b)"
| "oeq (SRealV a) (SRealV b) = (a = b)"
| "oeq (SStrV a) (SStrV b) = (a = b)"
| "oeq (SObjV a) (SObjV b) = (a = b)"
| "oeq _ _ = False"

definition cnt :: "sval multiset \<Rightarrow> sval \<Rightarrow> nat" where
  "cnt A x = size (filter_mset (oeq x) A)"

definition set_eq :: "sval multiset \<Rightarrow> sval multiset \<Rightarrow> bool" where
  "set_eq A B \<longleftrightarrow> (\<forall>x\<in>#A + B. (\<exists>y\<in>#A. oeq x y) = (\<exists>y\<in>#B. oeq x y))"

definition bag_eq :: "sval multiset \<Rightarrow> sval multiset \<Rightarrow> bool" where
  "bag_eq A B \<longleftrightarrow> (\<forall>x\<in>#A + B. cnt A x = cnt B x)"

fun val_eq :: "eqkind \<Rightarrow> oval \<Rightarrow> oval \<Rightarrow> bool" where
  "val_eq EqVal (VS a) (VS b) = oeq a b"
| "val_eq EqSet (VC _ A) (VC _ B) = set_eq A B"
| "val_eq EqBag (VC _ A) (VC _ B) = bag_eq A B"
| "val_eq _ (VS SUndef) (VS SUndef) = True"
| "val_eq _ _ _ = False"

subsection \<open>Operations\<close>

text \<open>Boolean operations: \<open>false\<close> dominates \<open>and\<close>, \<open>true\<close> dominates \<open>or\<close>, a
  \<open>false\<close> antecedent or a \<open>true\<close> consequent makes \<open>implies\<close> true; otherwise an
  undefined operand gives undefined.\<close>

fun o_and :: "oval \<Rightarrow> oval \<Rightarrow> oval" where
  "o_and (VS (SBoolV False)) _ = OFalse"
| "o_and _ (VS (SBoolV False)) = OFalse"
| "o_and (VS (SBoolV True)) (VS (SBoolV True)) = OTrue"
| "o_and _ _ = Undef"

fun o_or :: "oval \<Rightarrow> oval \<Rightarrow> oval" where
  "o_or (VS (SBoolV True)) _ = OTrue"
| "o_or _ (VS (SBoolV True)) = OTrue"
| "o_or (VS (SBoolV False)) (VS (SBoolV False)) = OFalse"
| "o_or _ _ = Undef"

fun o_xor :: "oval \<Rightarrow> oval \<Rightarrow> oval" where
  "o_xor (VS (SBoolV a)) (VS (SBoolV b)) = VS (SBoolV (a \<noteq> b))"
| "o_xor _ _ = Undef"

fun o_implies :: "oval \<Rightarrow> oval \<Rightarrow> oval" where
  "o_implies (VS (SBoolV False)) _ = OTrue"
| "o_implies _ (VS (SBoolV True)) = OTrue"
| "o_implies (VS (SBoolV True)) (VS (SBoolV False)) = OFalse"
| "o_implies _ _ = Undef"

datatype cmp = CLt | CLe | CGt | CGe

fun cmp_real :: "cmp \<Rightarrow> real \<Rightarrow> real \<Rightarrow> bool" where
  "cmp_real CLt x y = (x < y)"
| "cmp_real CLe x y = (x \<le> y)"
| "cmp_real CGt x y = (x > y)"
| "cmp_real CGe x y = (x \<ge> y)"

fun cmp_str :: "cmp \<Rightarrow> string \<Rightarrow> string \<Rightarrow> bool" where
  "cmp_str CLt x y = str_less x y"
| "cmp_str CLe x y = (x = y \<or> str_less x y)"
| "cmp_str CGt x y = str_less y x"
| "cmp_str CGe x y = (x = y \<or> str_less y x)"

fun o_cmp :: "cmp \<Rightarrow> oval \<Rightarrow> oval \<Rightarrow> oval" where
  "o_cmp c (VS (SStrV x)) (VS (SStrV y)) = VS (SBoolV (cmp_str c x y))"
| "o_cmp c (VS a) (VS b) =
     (case (num_of a, num_of b) of
        (Some x, Some y) \<Rightarrow> VS (SBoolV (cmp_real c x y))
      | _ \<Rightarrow> Undef)"
| "o_cmp c _ _ = Undef"

datatype arith = AAdd | ASub | AMul

fun ar_int :: "arith \<Rightarrow> int \<Rightarrow> int \<Rightarrow> int" where
  "ar_int AAdd x y = x + y" | "ar_int ASub x y = x - y" | "ar_int AMul x y = x * y"

fun ar_real :: "arith \<Rightarrow> real \<Rightarrow> real \<Rightarrow> real" where
  "ar_real AAdd x y = x + y" | "ar_real ASub x y = x - y" | "ar_real AMul x y = x * y"

fun o_arith :: "arith \<Rightarrow> oval \<Rightarrow> oval \<Rightarrow> oval" where
  "o_arith op (VS (SIntV x)) (VS (SIntV y)) = VS (SIntV (ar_int op x y))"
| "o_arith op (VS a) (VS b) =
     (case (num_of a, num_of b) of
        (Some x, Some y) \<Rightarrow> VS (SRealV (ar_real op x y))
      | _ \<Rightarrow> Undef)"
| "o_arith op _ _ = Undef"

fun o_div :: "oval \<Rightarrow> oval \<Rightarrow> oval" where
  "o_div (VS (SIntV x)) (VS (SIntV y)) = (if y = 0 then Undef else VS (SIntV (div_trunc x y)))"
| "o_div _ _ = Undef"

fun o_mod :: "oval \<Rightarrow> oval \<Rightarrow> oval" where
  "o_mod (VS (SIntV x)) (VS (SIntV y)) = (if y = 0 then Undef else VS (SIntV (mod_trunc x y)))"
| "o_mod _ _ = Undef"

text \<open>Sum: Integer if every element is an Integer, Real if every element is a
  number, undefined if some element is undefined.  USE types the result by the
  static element type (\<open>Set(Real){}->sum()\<close> is \<open>0.0\<close>); here it is \<open>0\<close>.  The
  difference is not observable in this fragment: Integer and Real values are
  compared and combined numerically, and \<open>div\<close>/\<open>mod\<close> only accept Integer
  operands.\<close>

fun is_intv :: "sval \<Rightarrow> bool" where "is_intv (SIntV _) = True" | "is_intv _ = False"
fun int_of :: "sval \<Rightarrow> int" where "int_of (SIntV i) = i" | "int_of _ = 0"
fun real_of :: "sval \<Rightarrow> real" where
  "real_of (SIntV i) = of_int i" | "real_of (SRealV r) = r" | "real_of _ = 0"

definition o_sum :: "sval multiset \<Rightarrow> sval" where
  "o_sum A =
     (if \<forall>x\<in>#A. is_intv x then SIntV (\<Sum>x\<in>#A. int_of x)
      else if \<forall>x\<in>#A. num_of x \<noteq> None then SRealV (\<Sum>x\<in>#A. real_of x)
      else SUndef)"

fun un_sem :: "unop \<Rightarrow> oval \<Rightarrow> oval" where
  "un_sem UNot (VS (SBoolV b)) = VS (SBoolV (\<not> b))"
| "un_sem UNeg (VS (SIntV i)) = VS (SIntV (- i))"
| "un_sem UNeg (VS (SRealV r)) = VS (SRealV (- r))"
| "un_sem UIsUndef v = VS (SBoolV (v = Undef))"
| "un_sem USize (VC k A) = VS (SIntV (int (size A)))"
| "un_sem UIsEmpty (VC k A) = VS (SBoolV (A = {#}))"
| "un_sem UNotEmpty (VC k A) = VS (SBoolV (A \<noteq> {#}))"
| "un_sem USum (VC k A) = VS (o_sum A)"
| "un_sem _ _ = Undef"

text \<open>\<open>includes\<close>, \<open>excludes\<close> and \<open>count\<close> on an undefined collection give
  \<open>false\<close>, \<open>false\<close> and \<open>0\<close> (USE, StandardOperationsCollection).\<close>

fun bin_sem :: "binop \<Rightarrow> oval \<Rightarrow> oval \<Rightarrow> oval" where
  "bin_sem BAnd a b = o_and a b"
| "bin_sem BOr a b = o_or a b"
| "bin_sem BXor a b = o_xor a b"
| "bin_sem BImplies a b = o_implies a b"
| "bin_sem (BEq k) a b = VS (SBoolV (val_eq k a b))"
| "bin_sem (BNeq k) a b = VS (SBoolV (\<not> val_eq k a b))"
| "bin_sem BLt a b = o_cmp CLt a b"
| "bin_sem BLe a b = o_cmp CLe a b"
| "bin_sem BGt a b = o_cmp CGt a b"
| "bin_sem BGe a b = o_cmp CGe a b"
| "bin_sem BAdd a b = o_arith AAdd a b"
| "bin_sem BSub a b = o_arith ASub a b"
| "bin_sem BMul a b = o_arith AMul a b"
| "bin_sem BDiv a b = o_div a b"
| "bin_sem BMod a b = o_mod a b"
| "bin_sem BIncludes a b =
     (case (a, b) of
        (VC k A, VS x) \<Rightarrow> VS (SBoolV (0 < cnt A x))
      | (VS SUndef, VS x) \<Rightarrow> OFalse
      | _ \<Rightarrow> Undef)"
| "bin_sem BExcludes a b =
     (case (a, b) of
        (VC k A, VS x) \<Rightarrow> VS (SBoolV (cnt A x = 0))
      | (VS SUndef, VS x) \<Rightarrow> OFalse
      | _ \<Rightarrow> Undef)"
| "bin_sem BCount a b =
     (case (a, b) of
        (VC k A, VS x) \<Rightarrow> VS (SIntV (int (cnt A x)))
      | (VS SUndef, VS x) \<Rightarrow> VS (SIntV 0)
      | _ \<Rightarrow> Undef)"

subsection \<open>Iterators\<close>

text \<open>\<open>select\<close> keeps an element iff its predicate is \<open>true\<close>, \<open>reject\<close> iff it
  is not \<open>true\<close>.  As in USE, an undefined predicate counts as \<open>false\<close> in
  \<open>forAll\<close> and \<open>exists\<close>.  \<open>collect\<close> yields a Bag.  An undefined source
  collection makes the iterator undefined.\<close>

fun to_sval :: "oval \<Rightarrow> sval" where
  "to_sval (VS s) = s"
| "to_sval (VC _ _) = SUndef"

fun iter_sem :: "iter \<Rightarrow> ckind \<Rightarrow> sval multiset \<Rightarrow> (sval \<Rightarrow> oval) \<Rightarrow> oval" where
  "iter_sem ISelect k A f = VC k (filter_mset (\<lambda>v. f v = OTrue) A)"
| "iter_sem IReject k A f = VC k (filter_mset (\<lambda>v. f v \<noteq> OTrue) A)"
| "iter_sem ICollect k A f = VC KBag (image_mset (to_sval \<circ> f) A)"
| "iter_sem IForAll k A f = VS (SBoolV (\<forall>v\<in>#A. f v = OTrue))"
| "iter_sem IExists k A f = VS (SBoolV (\<exists>v\<in>#A. f v = OTrue))"


section \<open>Evaluation on the object model\<close>

text \<open>Extent of a class (\<open>C.allInstances()\<close>): the objects whose dynamic class
  conforms to \<open>C\<close>.\<close>

definition extent :: "uml_model \<Rightarrow> ostate \<Rightarrow> cname \<Rightarrow> sval multiset" where
  "extent M \<sigma> C = mset (map (SObjV \<circ> fst) (filter (\<lambda>(ob, c). subclass_of M c C) (st_objects \<sigma>)))"

text \<open>Navigation from object \<open>ob\<close> over association \<open>A\<close> in direction \<open>dir\<close>: the
  far ends of the links of \<open>A\<close> whose near end is \<open>ob\<close>.  With upper bound at
  most one the result is that object, or undefined if there is no link;
  otherwise it is the collection of the far ends, one per link.\<close>

fun lnear :: "navdir \<Rightarrow> assoc_name \<times> oid \<times> oid \<Rightarrow> oid" where
  "lnear L2R (A, l, r) = l" | "lnear R2L (A, l, r) = r"

fun lfar :: "navdir \<Rightarrow> assoc_name \<times> oid \<times> oid \<Rightarrow> oid" where
  "lfar L2R (A, l, r) = r" | "lfar R2L (A, l, r) = l"

definition nav_targets :: "ostate \<Rightarrow> assoc_name \<Rightarrow> navdir \<Rightarrow> oid \<Rightarrow> oid list" where
  "nav_targets \<sigma> A dir ob =
     map (lfar dir) (filter (\<lambda>lk. fst lk = A \<and> lnear dir lk = ob) (st_links \<sigma>))"

text \<open>Navigation.  A to-many end yields the Set of linked objects.  A to-one
  end yields the linked object, or undefined when there is none.  More than
  one link at a to-one end is an error in USE; a conforming state has none
  (multiplicities, \<open>state_conforms\<close>), so the \<open>Undef\<close> of that case is never
  reached.\<close>

definition nav_value :: "uml_model \<Rightarrow> ostate \<Rightarrow> assoc_name \<Rightarrow> navdir \<Rightarrow> oid \<Rightarrow> oval" where
  "nav_value M \<sigma> A dir ob =
     (case find_assoc M A of
        None \<Rightarrow> Undef
      | Some d \<Rightarrow>
          (let e = far_end dir d; ts = nav_targets \<sigma> A dir ob in
           if upper_le_one (ae_upper e) then
             (case ts of [t] \<Rightarrow> VS (SObjV t) | _ \<Rightarrow> Undef)
           else VC KSet (mset (map SObjV ts))))"

type_synonym oenv = "vname \<Rightarrow> oval option"

primrec oeval :: "uml_model \<Rightarrow> ostate \<Rightarrow> oid \<Rightarrow> oenv \<Rightarrow> oexpr \<Rightarrow> oval" where
  "oeval M \<sigma> s \<rho> (OBoolLit b) = VS (SBoolV b)"
| "oeval M \<sigma> s \<rho> (OIntLit i) = VS (SIntV i)"
| "oeval M \<sigma> s \<rho> (ORealLit r) = VS (SRealV r)"
| "oeval M \<sigma> s \<rho> (OStrLit x) = VS (SStrV x)"
| "oeval M \<sigma> s \<rho> OSelf = VS (SObjV s)"
| "oeval M \<sigma> s \<rho> (OVar x) = (case \<rho> x of Some v \<Rightarrow> v | None \<Rightarrow> Undef)"
| "oeval M \<sigma> s \<rho> (OLet x T e b) = oeval M \<sigma> s (\<rho>(x \<mapsto> oeval M \<sigma> s \<rho> e)) b"
| "oeval M \<sigma> s \<rho> (OIf c t f) =
     (case oeval M \<sigma> s \<rho> c of
        VS (SBoolV True) \<Rightarrow> oeval M \<sigma> s \<rho> t
      | VS (SBoolV False) \<Rightarrow> oeval M \<sigma> s \<rho> f
      | _ \<Rightarrow> Undef)"
| "oeval M \<sigma> s \<rho> (OAttr e ak) =
     (case oeval M \<sigma> s \<rho> e of
        VS (SObjV ob) \<Rightarrow>
          (case st_slots \<sigma> ob ak of Some p \<Rightarrow> VS (sval_of_pval p) | None \<Rightarrow> Undef)
      | _ \<Rightarrow> Undef)"
| "oeval M \<sigma> s \<rho> (ONav e A dir) =
     (case oeval M \<sigma> s \<rho> e of
        VS (SObjV ob) \<Rightarrow> nav_value M \<sigma> A dir ob
      | _ \<Rightarrow> Undef)"
| "oeval M \<sigma> s \<rho> (OAllInstances c) = VC KSet (extent M \<sigma> c)"
| "oeval M \<sigma> s \<rho> (OUn op e) = un_sem op (oeval M \<sigma> s \<rho> e)"
| "oeval M \<sigma> s \<rho> (OBin op a b) = bin_sem op (oeval M \<sigma> s \<rho> a) (oeval M \<sigma> s \<rho> b)"
| "oeval M \<sigma> s \<rho> (OIter it src x body) =
     (case oeval M \<sigma> s \<rho> src of
        VC k A \<Rightarrow> iter_sem it k A (\<lambda>v. oeval M \<sigma> s (\<rho>(x \<mapsto> VS v)) body)
      | _ \<Rightarrow> Undef)"

text \<open>The objects that violate an invariant: the instances of the context
  class on which the body does not evaluate to \<open>true\<close> (\<open>false\<close> or undefined).\<close>

definition violations :: "uml_model \<Rightarrow> ostate \<Rightarrow> oinvariant \<Rightarrow> oid set" where
  "violations M \<sigma> I =
     {ob. is_instance M \<sigma> ob (inv_ctx I) \<and>
          oeval M \<sigma> ob Map.empty (inv_body I) \<noteq> OTrue}"


section \<open>Type soundness\<close>

fun sval_ty :: "uml_model \<Rightarrow> ostate \<Rightarrow> sval \<Rightarrow> stype \<Rightarrow> bool" where
  "sval_ty M \<sigma> SUndef t = True"
| "sval_ty M \<sigma> (SBoolV _) t = (t = SPrim TBoolean)"
| "sval_ty M \<sigma> (SIntV _) t = (t = SPrim TInteger \<or> t = SPrim TReal)"
| "sval_ty M \<sigma> (SRealV _) t = (t = SPrim TReal)"
| "sval_ty M \<sigma> (SStrV _) t = (t = SPrim TString)"
| "sval_ty M \<sigma> (SObjV ob) t = (\<exists>c. t = SClass c \<and> is_instance M \<sigma> ob c)"

fun val_ty :: "uml_model \<Rightarrow> ostate \<Rightarrow> oval \<Rightarrow> otype \<Rightarrow> bool" where
  "val_ty M \<sigma> (VS v) (TS t) = sval_ty M \<sigma> v t"
| "val_ty M \<sigma> (VS v) (TC k t) = (v = SUndef)"
| "val_ty M \<sigma> (VC k' A) (TC k t) = (k' = k \<and> (\<forall>x\<in>#A. sval_ty M \<sigma> x t))"
| "val_ty M \<sigma> (VC k' A) (TS t) = False"

definition env_ty :: "uml_model \<Rightarrow> ostate \<Rightarrow> tenv \<Rightarrow> oenv \<Rightarrow> bool" where
  "env_ty M \<sigma> \<Gamma> \<rho> \<longleftrightarrow> (\<forall>x T. \<Gamma> x = Some T \<longrightarrow> (\<exists>v. \<rho> x = Some v \<and> val_ty M \<sigma> v T))"

lemma env_ty_upd:
  "env_ty M \<sigma> \<Gamma> \<rho> \<Longrightarrow> val_ty M \<sigma> v T \<Longrightarrow> env_ty M \<sigma> (\<Gamma>(x \<mapsto> T)) (\<rho>(x \<mapsto> v))"
  unfolding env_ty_def by auto

lemma sval_ty_conf: "sval_ty M \<sigma> v s \<Longrightarrow> sconf M s t \<Longrightarrow> sval_ty M \<sigma> v t"
  by (cases "(M, s, t)" rule: sconf.cases; cases v) (auto intro: is_instance_up)

lemma val_ty_conf: "val_ty M \<sigma> v T \<Longrightarrow> conf M T T' \<Longrightarrow> val_ty M \<sigma> v T'"
  by (cases v; cases T; cases T') (auto intro: sval_ty_conf)

lemma val_ty_join:
  assumes "tjoin M T1 T2 = Some T"
  shows "val_ty M \<sigma> v T1 \<Longrightarrow> val_ty M \<sigma> v T" and "val_ty M \<sigma> v T2 \<Longrightarrow> val_ty M \<sigma> v T"
  using assms
  by (cases T1; cases T2; auto simp: sjoin_def split: if_splits intro: val_ty_conf sval_ty_conf)+

lemma sval_ty_num: "sval_ty M \<sigma> v s \<Longrightarrow> is_num s \<Longrightarrow> v = SUndef \<or> num_of v \<noteq> None"
  by (cases v; cases s rule: is_num.cases) auto

lemma num_join_cases:
  "num_join s t = Some u \<Longrightarrow> is_num s \<and> is_num t \<and> is_num u \<and>
     (u = SPrim TInteger \<longleftrightarrow> s = SPrim TInteger \<and> t = SPrim TInteger)"
  by (cases "(s, t)" rule: num_join.cases) auto

lemma un_sem_ty:
  assumes U: "unop_type op T = Some U" and V: "val_ty M \<sigma> v T"
  shows "val_ty M \<sigma> (un_sem op v) U"
proof (cases op)
  case UNot
  with U have "T = TBool" "U = TBool"
    by (cases "(op, T)" rule: unop_type.cases; simp)+
  with V UNot show ?thesis
    apply (cases v)
    subgoal for x by (cases x) auto
    by auto
next
  case UNeg
  with U obtain s where "T = TS s" "is_num s" "U = TS s"
    by (cases "(op, T)" rule: unop_type.cases) (auto split: if_splits)
  with V UNeg show ?thesis
    apply (cases v)
    subgoal for x by (cases x; cases s rule: is_num.cases) auto
    by auto
next
  case UIsUndef
  with U have "U = TBool" by (cases "(op, T)" rule: unop_type.cases; simp)
  with UIsUndef show ?thesis by simp
next
  case USize
  with U obtain k s where "T = TC k s" "U = TInt"
    by (cases "(op, T)" rule: unop_type.cases) auto
  with V USize show ?thesis by (cases v) auto
next
  case UIsEmpty
  with U obtain k s where "T = TC k s" "U = TBool"
    by (cases "(op, T)" rule: unop_type.cases) auto
  with V UIsEmpty show ?thesis by (cases v) auto
next
  case UNotEmpty
  with U obtain k s where "T = TC k s" "U = TBool"
    by (cases "(op, T)" rule: unop_type.cases) auto
  with V UNotEmpty show ?thesis by (cases v) auto
next
  case USum
  then obtain k s where T: "T = TC k s" "is_num s" "U = TS s"
    using U by (cases "(op, T)" rule: unop_type.cases) (auto split: if_splits)
  show ?thesis
  proof (cases v)
    case (VC k' A)
    then have EL: "\<forall>x\<in>#A. sval_ty M \<sigma> x s" using V T by simp
    have "sval_ty M \<sigma> (o_sum A) s"
    proof (cases "\<forall>x\<in>#A. is_intv x")
      case True then show ?thesis using T(2) by (cases s rule: is_num.cases) (auto simp: o_sum_def)
    next
      case False
      show ?thesis
      proof (cases "\<forall>x\<in>#A. num_of x \<noteq> None")
        case True
        from False obtain x where X: "x \<in># A" "\<not> is_intv x" by blast
        with True have "num_of x \<noteq> None" by blast
        with X EL T(2) have "s = SPrim TReal"
          by (cases x; cases s rule: is_num.cases) auto
        then show ?thesis using False True by (auto simp: o_sum_def)
      qed (use False in \<open>auto simp: o_sum_def\<close>)
    qed
    then show ?thesis using USum T VC by simp
  next
    case (VS x)
    then show ?thesis using USum T V by simp
  qed
qed


lemma undef_ty[simp]: "val_ty M \<sigma> Undef T"
  by (cases T) auto

lemma bool_ty[simp]: "val_ty M \<sigma> (VS (SBoolV b)) TBool"
  by simp

lemma o_and_ty: "val_ty M \<sigma> (o_and a b) TBool"
  by (induct a b rule: o_and.induct) auto
lemma o_or_ty: "val_ty M \<sigma> (o_or a b) TBool"
  by (induct a b rule: o_or.induct) auto
lemma o_xor_ty: "val_ty M \<sigma> (o_xor a b) TBool"
  by (induct a b rule: o_xor.induct) auto
lemma o_implies_ty: "val_ty M \<sigma> (o_implies a b) TBool"
  by (induct a b rule: o_implies.induct) auto
lemma o_cmp_ty: "val_ty M \<sigma> (o_cmp c a b) TBool"
  by (induct c a b rule: o_cmp.induct) (auto split: option.splits)

lemma o_div_ty: "val_ty M \<sigma> (o_div a b) TInt"
  by (induct a b rule: o_div.induct) auto
lemma o_mod_ty: "val_ty M \<sigma> (o_mod a b) TInt"
  by (induct a b rule: o_mod.induct) auto

lemma o_arith_ty:
  assumes "val_ty M \<sigma> a (TS s)" "val_ty M \<sigma> b (TS t)" "num_join s t = Some u"
  shows "val_ty M \<sigma> (o_arith op a b) (TS u)"
proof -
  obtain x y where A: "a = VS x" "b = VS y" using assms(1,2) by (cases a; cases b) auto
  have N: "is_num s" "is_num t" "u = SPrim TInteger \<longleftrightarrow> s = SPrim TInteger \<and> t = SPrim TInteger"
    "is_num u"
    using num_join_cases[OF assms(3)] by auto
  have X: "sval_ty M \<sigma> x s" "sval_ty M \<sigma> y t" using assms(1,2) A by auto
  show ?thesis
    using X N A
    by (cases x; cases y; cases s rule: is_num.cases; cases t rule: is_num.cases;
        cases u rule: is_num.cases) (auto split: option.splits)
qed

lemma bin_sem_ty:
  assumes U: "binop_type op Ta Tb = Some U" and A: "val_ty M \<sigma> a Ta" and B: "val_ty M \<sigma> b Tb"
  shows "val_ty M \<sigma> (bin_sem op a b) U"
proof (cases op)
  case BAdd
  then obtain s t u where "Ta = TS s" "Tb = TS t" "num_join s t = Some u" "U = TS u"
    using U by (cases "(Ta, Tb)" rule: arith_type.cases) auto
  then show ?thesis using A B BAdd o_arith_ty by simp
next
  case BSub
  then obtain s t u where "Ta = TS s" "Tb = TS t" "num_join s t = Some u" "U = TS u"
    using U by (cases "(Ta, Tb)" rule: arith_type.cases) auto
  then show ?thesis using A B BSub o_arith_ty by simp
next
  case BMul
  then obtain s t u where "Ta = TS s" "Tb = TS t" "num_join s t = Some u" "U = TS u"
    using U by (cases "(Ta, Tb)" rule: arith_type.cases) auto
  then show ?thesis using A B BMul o_arith_ty by simp
next
  case BIncludes
  then show ?thesis using U
    by (cases "(TBool, Ta, Tb)" rule: member_type.cases)
       (auto split: oval.splits sval.splits)
next
  case BExcludes
  then show ?thesis using U
    by (cases "(TBool, Ta, Tb)" rule: member_type.cases)
       (auto split: oval.splits sval.splits)
next
  case BCount
  then show ?thesis using U
    by (cases "(TInt, Ta, Tb)" rule: member_type.cases)
       (auto split: oval.splits sval.splits)
qed (use U in \<open>auto simp: bool_type_def int_type_def o_and_ty o_or_ty o_xor_ty o_implies_ty
       o_cmp_ty o_div_ty o_mod_ty split: if_splits elim: eq_type.elims cmp_type.elims\<close>)

lemma extent_ty:
  assumes "state_conforms M \<sigma>"
  shows "val_ty M \<sigma> (VC KSet (extent M \<sigma> C)) (TC KSet (SClass C))"
proof -
  have D: "distinct (obj_ids \<sigma>)" using assms by (rule state_conforms_distinct)
  show ?thesis
    using in_objects_class_of[OF D]
    by (auto simp: extent_def is_instance_def)
qed

lemma nav_targets_ty:
  assumes SC: "state_conforms M \<sigma>" and FA: "find_assoc M A = Some d"
      and T: "t \<in> set (nav_targets \<sigma> A dir ob)"
  shows "is_instance M \<sigma> t (ae_class (far_end dir d))"
proof -
  obtain l r where L: "(A, l, r) \<in> set (st_links \<sigma>)"
      and TT: "t = lfar dir (A, l, r)"
    using T unfolding nav_targets_def by auto
  obtain d' where "find_assoc M A = Some d'" "is_instance M \<sigma> l (ae_class (as_left d'))"
      "is_instance M \<sigma> r (ae_class (as_right d'))"
    using state_conforms_link[OF SC L] by blast
  with FA TT show ?thesis by (cases dir) auto
qed

lemma nav_value_ty:
  assumes SC: "state_conforms M \<sigma>" and FA: "find_assoc M A = Some d"
  shows "val_ty M \<sigma> (nav_value M \<sigma> A dir ob) (nav_type (far_end dir d))"
  using nav_targets_ty[OF SC FA, of _ dir ob]
  unfolding nav_value_def nav_type_def using FA
  by (auto simp: Let_def split: list.splits)

lemma slot_ty:
  assumes WF: "model_wf M" and SC: "state_conforms M \<sigma>"
      and FA: "find_attr M ak = Some d" and SL: "st_slots \<sigma> ob ak = Some p"
  shows "sval_ty M \<sigma> (sval_of_pval p) (SPrim (ad_type d))"
proof -
  obtain c d' where D': "applicable M c d'" "attr_ref d' = ak" "pval_has_type p (ad_type d')"
    using state_conforms_slot[OF SC SL] by blast
  have "find_attr M (attr_ref d') = Some d'"
    using WF D'(1) by (intro find_attr_unique) (auto simp: model_wf_def applicable_def)
  with FA D'(2) have "d' = d" by simp
  with D'(3) show ?thesis by (cases p; cases "ad_type d") auto
qed

lemma iter_sem_ty:
  assumes IT: "iter_type it k s Tb = Some U"
      and EL: "\<forall>x\<in>#A. sval_ty M \<sigma> x s"
      and F: "\<forall>x\<in>#A. val_ty M \<sigma> (f x) Tb"
  shows "val_ty M \<sigma> (iter_sem it k A f) U"
proof (cases it)
  case ICollect
  then obtain t where "Tb = TS t" "U = TC KBag t"
    using IT by (cases "(it, k, s, Tb)" rule: iter_type.cases) auto
  moreover have "\<forall>x\<in>#A. \<exists>y. f x = VS y \<and> sval_ty M \<sigma> y t"
    using F calculation by (metis val_ty.elims(2) otype.inject(1) otype.distinct(1))
  ultimately show ?thesis using ICollect by force
qed (use IT EL in \<open>auto elim: iter_type.elims\<close>)

theorem oeval_ty:
  assumes WF: "model_wf M" and SC: "state_conforms M \<sigma>" and SELF: "is_instance M \<sigma> s C"
  shows "typeof M C \<Gamma> e = Some T \<Longrightarrow> env_ty M \<sigma> \<Gamma> \<rho> \<Longrightarrow> val_ty M \<sigma> (oeval M \<sigma> s \<rho> e) T"
proof (induction e arbitrary: \<Gamma> \<rho> T)
  case OSelf
  then show ?case using SELF by (auto split: if_splits)
next
  case (OVar x)
  then obtain v where "\<rho> x = Some v" "val_ty M \<sigma> v T" unfolding env_ty_def by auto
  then show ?case by simp
next
  case (OLet x T0 e b)
  then obtain T' where TE: "typeof M C \<Gamma> e = Some T'" "conf M T' T0"
      and TB: "typeof M C (\<Gamma>(x \<mapsto> T0)) b = Some T"
    by (auto split: option.splits if_splits)
  have V: "val_ty M \<sigma> (oeval M \<sigma> s \<rho> e) T0"
    using OLet.IH(1)[OF TE(1) OLet.prems(2)] TE(2) by (rule val_ty_conf)
  show ?case
    using OLet.IH(2)[OF TB env_ty_upd[OF OLet.prems(2) V]] by (simp add: fun_upd_def)
next
  case (OIf c t f)
  then obtain T1 T2 where TC: "typeof M C \<Gamma> c = Some TBool"
      and T1: "typeof M C \<Gamma> t = Some T1" and T2: "typeof M C \<Gamma> f = Some T2"
      and J: "tjoin M T1 T2 = Some T"
    by (auto split: option.splits otype.splits stype.splits ptype.splits)
  have "val_ty M \<sigma> (oeval M \<sigma> s \<rho> c) TBool" using OIf.IH(1)[OF TC OIf.prems(2)] .
  then show ?case
    using OIf.IH(2)[OF T1 OIf.prems(2)] OIf.IH(3)[OF T2 OIf.prems(2)] val_ty_join[OF J]
    by (auto split: oval.splits sval.splits bool.splits)
next
  case (OAttr e ak)
  then obtain c d where TE: "typeof M C \<Gamma> e = Some (TS (SClass c))"
      and FA: "find_attr M ak = Some d" and T: "T = TS (SPrim (ad_type d))"
    by (auto split: option.splits otype.splits stype.splits if_splits)
  have "val_ty M \<sigma> (oeval M \<sigma> s \<rho> e) (TS (SClass c))" using OAttr.IH[OF TE OAttr.prems(2)] .
  then show ?case
    using slot_ty[OF WF SC FA] T
    by (auto split: oval.splits sval.splits option.splits elim: sval_ty.elims)
next
  case (ONav e A dir)
  then obtain c d where TE: "typeof M C \<Gamma> e = Some (TS (SClass c))"
      and FA: "find_assoc M A = Some d" and T: "T = nav_type (far_end dir d)"
    by (auto split: option.splits otype.splits stype.splits if_splits)
  have "val_ty M \<sigma> (oeval M \<sigma> s \<rho> e) (TS (SClass c))" using ONav.IH[OF TE ONav.prems(2)] .
  then show ?case
    using nav_value_ty[OF SC FA] T
    by (auto split: oval.splits sval.splits)
next
  case (OAllInstances c)
  then show ?case using extent_ty[OF SC] by (auto split: if_splits)
next
  case (OUn op e)
  then obtain T' where "typeof M C \<Gamma> e = Some T'" "unop_type op T' = Some T"
    by (auto split: option.splits)
  then show ?case using OUn.IH OUn.prems(2) un_sem_ty by auto
next
  case (OBin op a b)
  then obtain Ta Tb where "typeof M C \<Gamma> a = Some Ta" "typeof M C \<Gamma> b = Some Tb"
      "binop_type op Ta Tb = Some T"
    by (auto split: option.splits)
  then show ?case using OBin.IH OBin.prems(2) bin_sem_ty by auto
next
  case (OIter it src x body)
  then obtain k st Tb where TS: "typeof M C \<Gamma> src = Some (TC k st)"
      and TB: "typeof M C (\<Gamma>(x \<mapsto> TS st)) body = Some Tb"
      and IT: "iter_type it k st Tb = Some T"
    by (auto split: option.splits otype.splits)
  have VS: "val_ty M \<sigma> (oeval M \<sigma> s \<rho> src) (TC k st)" using OIter.IH(1)[OF TS OIter.prems(2)] .
  show ?case
  proof (cases "oeval M \<sigma> s \<rho> src")
    case (VC k' A)
    with VS have K: "k' = k" and EL: "\<forall>v\<in>#A. sval_ty M \<sigma> v st" by auto
    have "\<forall>v\<in>#A. val_ty M \<sigma> (oeval M \<sigma> s (\<rho>(x \<mapsto> VS v)) body) Tb"
      using OIter.IH(2)[OF TB env_ty_upd[OF OIter.prems(2)]] EL by (simp add: fun_upd_def)
    then show ?thesis using VC K iter_sem_ty[OF IT EL] by simp
  qed (use VS in auto)
qed auto

corollary inv_value_bool:
  assumes "model_wf M" "state_conforms M \<sigma>" "inv_wf M I" "is_instance M \<sigma> ob (inv_ctx I)"
  shows "oeval M \<sigma> ob Map.empty (inv_body I) \<in> {OTrue, OFalse, Undef}"
proof -
  have "val_ty M \<sigma> (oeval M \<sigma> ob Map.empty (inv_body I)) TBool"
    using oeval_ty[OF assms(1,2,4)] assms(3) by (auto simp: inv_wf_def env_ty_def)
  then show ?thesis
    apply (cases "oeval M \<sigma> ob Map.empty (inv_body I)")
    subgoal for x by (cases x) auto
    by auto
qed

end
