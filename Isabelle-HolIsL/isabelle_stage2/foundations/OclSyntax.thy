theory OclSyntax
  imports ClassModel
begin

section \<open>OCL abstract syntax\<close>

text \<open>
  This is the abstract syntax of OCL in the sense of the OMG OCL metamodel
  (OCL 2.4, chapter 8): an expression does not refer to model elements by
  name but by the element itself.  Name resolution, overload resolution and
  implicit typing are the job of a front end that produces this AST from
  concrete OCL text:

    \<^item> an attribute call refers to the attribute \<open>(owner, name)\<close>
      (AttributeCallExp.referredAttribute);
    \<^item> a navigation refers to the association and the navigated direction
      (AssociationEndCallExp.referredAssociationEnd);
    \<^item> an operation call refers to the operation, for example \<open>Set::=\<close>
      as opposed to \<open>Bag::=\<close> or \<open>OclAny::=\<close> (OperationCallExp.referredOperation);
    \<^item> a let variable carries its declared type (LetExp.variable.type).

  Collections are Set and Bag of non-collection elements.  Nested
  collections, Sequence and OrderedSet, tuples, and user-defined operations
  are outside the fragment.
\<close>

datatype stype = SPrim ptype | SClass cname   \<comment> \<open>non-collection types\<close>

datatype ckind = KSet | KBag

datatype otype = TS stype | TC ckind stype    \<comment> \<open>\<open>T\<close> or \<open>Set(T)\<close>/\<open>Bag(T)\<close>\<close>

abbreviation TBool :: otype where "TBool \<equiv> TS (SPrim TBoolean)"
abbreviation TInt  :: otype where "TInt \<equiv> TS (SPrim TInteger)"
abbreviation TRealT :: otype where "TRealT \<equiv> TS (SPrim TReal)"
abbreviation TStr  :: otype where "TStr \<equiv> TS (SPrim TString)"

text \<open>Resolved overloads of \<open>=\<close>/\<open>&lt;&gt;\<close>: \<open>OclAny::=\<close>, \<open>Set::=\<close>, \<open>Bag::=\<close>.\<close>

datatype eqkind = EqVal | EqSet | EqBag

datatype unop = UNot | UNeg | UIsUndef | USize | UIsEmpty | UNotEmpty | USum

datatype binop =
    BAnd | BOr | BXor | BImplies
  | BEq eqkind | BNeq eqkind
  | BLt | BLe | BGt | BGe
  | BAdd | BSub | BMul | BDiv | BMod
  | BIncludes | BExcludes | BCount

datatype iter = ISelect | IReject | ICollect | IForAll | IExists

datatype oexpr =
    OBoolLit bool
  | OIntLit int
  | ORealLit real
  | OStrLit string
  | OSelf
  | OVar vname
  | OLet vname otype oexpr oexpr             \<comment> \<open>\<open>let x : T = e in b\<close>\<close>
  | OIf oexpr oexpr oexpr
  | OAttr oexpr "cname \<times> aname"            \<comment> \<open>\<open>e.a\<close>, \<open>a\<close> resolved\<close>
  | ONav oexpr assoc_name navdir            \<comment> \<open>\<open>e.role\<close>, end resolved\<close>
  | OAllInstances cname
  | OUn unop oexpr
  | OBin binop oexpr oexpr
  | OIter iter oexpr vname oexpr            \<comment> \<open>\<open>src->it(x | body)\<close>\<close>

record oinvariant =
  inv_name :: string
  inv_ctx  :: cname
  inv_body :: oexpr


section \<open>Static semantics\<close>

subsection \<open>Conformance\<close>

fun is_num :: "stype \<Rightarrow> bool" where
  "is_num (SPrim TInteger) = True"
| "is_num (SPrim TReal) = True"
| "is_num _ = False"

text \<open>Integer conforms to Real; a class conforms to its generalizations.\<close>

fun sconf :: "uml_model \<Rightarrow> stype \<Rightarrow> stype \<Rightarrow> bool" where
  "sconf M (SPrim TInteger) (SPrim TReal) = True"
| "sconf M (SPrim p) (SPrim q) = (p = q)"
| "sconf M (SClass c) (SClass d) = subclass_of M c d"
| "sconf M _ _ = False"

fun conf :: "uml_model \<Rightarrow> otype \<Rightarrow> otype \<Rightarrow> bool" where
  "conf M (TS s) (TS t) = sconf M s t"
| "conf M (TC k s) (TC k' t) = (k = k' \<and> sconf M s t)"
| "conf M _ _ = False"

definition sjoin :: "uml_model \<Rightarrow> stype \<Rightarrow> stype \<Rightarrow> stype option" where
  "sjoin M s t = (if sconf M s t then Some t else if sconf M t s then Some s else None)"

fun tjoin :: "uml_model \<Rightarrow> otype \<Rightarrow> otype \<Rightarrow> otype option" where
  "tjoin M (TS s) (TS t) = map_option TS (sjoin M s t)"
| "tjoin M (TC k s) (TC k' t) = (if k = k' then map_option (TC k) (sjoin M s t) else None)"
| "tjoin M _ _ = None"

fun num_join :: "stype \<Rightarrow> stype \<Rightarrow> stype option" where
  "num_join (SPrim TInteger) (SPrim TInteger) = Some (SPrim TInteger)"
| "num_join (SPrim TInteger) (SPrim TReal) = Some (SPrim TReal)"
| "num_join (SPrim TReal) (SPrim TInteger) = Some (SPrim TReal)"
| "num_join (SPrim TReal) (SPrim TReal) = Some (SPrim TReal)"
| "num_join _ _ = None"

subsection \<open>Typing\<close>

type_synonym tenv = "vname \<Rightarrow> otype option"

fun unop_type :: "unop \<Rightarrow> otype \<Rightarrow> otype option" where
  "unop_type UNot (TS (SPrim TBoolean)) = Some TBool"
| "unop_type UNeg (TS s) = (if is_num s then Some (TS s) else None)"
| "unop_type UIsUndef T = Some TBool"
| "unop_type USize (TC k s) = Some TInt"
| "unop_type UIsEmpty (TC k s) = Some TBool"
| "unop_type UNotEmpty (TC k s) = Some TBool"
| "unop_type USum (TC k s) = (if is_num s then Some (TS s) else None)"
| "unop_type _ _ = None"

fun eq_type :: "eqkind \<Rightarrow> otype \<Rightarrow> otype \<Rightarrow> otype option" where
  "eq_type EqVal (TS _) (TS _) = Some TBool"
| "eq_type EqSet (TC KSet _) (TC KSet _) = Some TBool"
| "eq_type EqBag (TC KBag _) (TC KBag _) = Some TBool"
| "eq_type _ _ _ = None"

fun cmp_type :: "otype \<Rightarrow> otype \<Rightarrow> otype option" where
  "cmp_type (TS s) (TS t) =
     (if (is_num s \<and> is_num t) \<or> (s = SPrim TString \<and> t = SPrim TString) then Some TBool else None)"
| "cmp_type _ _ = None"

fun arith_type :: "otype \<Rightarrow> otype \<Rightarrow> otype option" where
  "arith_type (TS s) (TS t) = map_option TS (num_join s t)"
| "arith_type _ _ = None"

definition bool_type :: "otype \<Rightarrow> otype \<Rightarrow> otype option" where
  "bool_type a b = (if a = TBool \<and> b = TBool then Some TBool else None)"

definition int_type :: "otype \<Rightarrow> otype \<Rightarrow> otype option" where
  "int_type a b = (if a = TInt \<and> b = TInt then Some TInt else None)"

fun member_type :: "otype \<Rightarrow> otype \<Rightarrow> otype \<Rightarrow> otype option" where
  "member_type R (TC _ _) (TS _) = Some R"
| "member_type R _ _ = None"

primrec binop_type :: "binop \<Rightarrow> otype \<Rightarrow> otype \<Rightarrow> otype option" where
  "binop_type BAnd a b = bool_type a b"
| "binop_type BOr a b = bool_type a b"
| "binop_type BXor a b = bool_type a b"
| "binop_type BImplies a b = bool_type a b"
| "binop_type (BEq k) a b = eq_type k a b"
| "binop_type (BNeq k) a b = eq_type k a b"
| "binop_type BLt a b = cmp_type a b"
| "binop_type BLe a b = cmp_type a b"
| "binop_type BGt a b = cmp_type a b"
| "binop_type BGe a b = cmp_type a b"
| "binop_type BAdd a b = arith_type a b"
| "binop_type BSub a b = arith_type a b"
| "binop_type BMul a b = arith_type a b"
| "binop_type BDiv a b = int_type a b"
| "binop_type BMod a b = int_type a b"
| "binop_type BIncludes a b = member_type TBool a b"
| "binop_type BExcludes a b = member_type TBool a b"
| "binop_type BCount a b = member_type TInt a b"

fun iter_type :: "iter \<Rightarrow> ckind \<Rightarrow> stype \<Rightarrow> otype \<Rightarrow> otype option" where
  "iter_type ISelect k s (TS (SPrim TBoolean)) = Some (TC k s)"
| "iter_type IReject k s (TS (SPrim TBoolean)) = Some (TC k s)"
| "iter_type ICollect k s (TS t) = Some (TC KBag t)"
| "iter_type IForAll k s (TS (SPrim TBoolean)) = Some TBool"
| "iter_type IExists k s (TS (SPrim TBoolean)) = Some TBool"
| "iter_type _ _ _ _ = None"

text \<open>Navigation result (USE): the far-end class, as a single object for an
  upper bound of at most one, otherwise a Set (links are never duplicated).\<close>

definition nav_type :: "assoc_end \<Rightarrow> otype" where
  "nav_type e =
     (if upper_le_one (ae_upper e) then TS (SClass (ae_class e))
      else TC KSet (SClass (ae_class e)))"

fun typeof :: "uml_model \<Rightarrow> cname \<Rightarrow> tenv \<Rightarrow> oexpr \<Rightarrow> otype option" where
  "typeof M C \<Gamma> (OBoolLit b) = Some TBool"
| "typeof M C \<Gamma> (OIntLit i) = Some TInt"
| "typeof M C \<Gamma> (ORealLit r) = Some TRealT"
| "typeof M C \<Gamma> (OStrLit s) = Some TStr"
| "typeof M C \<Gamma> OSelf = (if C \<in> set (class_names M) then Some (TS (SClass C)) else None)"
| "typeof M C \<Gamma> (OVar x) = \<Gamma> x"
| "typeof M C \<Gamma> (OLet x T e b) =
     (case typeof M C \<Gamma> e of
        Some T' \<Rightarrow> if conf M T' T then typeof M C (\<Gamma>(x \<mapsto> T)) b else None
      | None \<Rightarrow> None)"
| "typeof M C \<Gamma> (OIf c t f) =
     (case (typeof M C \<Gamma> c, typeof M C \<Gamma> t, typeof M C \<Gamma> f) of
        (Some (TS (SPrim TBoolean)), Some T1, Some T2) \<Rightarrow> tjoin M T1 T2
      | _ \<Rightarrow> None)"
| "typeof M C \<Gamma> (OAttr e ak) =
     (case (typeof M C \<Gamma> e, find_attr M ak) of
        (Some (TS (SClass c)), Some d) \<Rightarrow>
          if subclass_of M c (ad_owner d) then Some (TS (SPrim (ad_type d))) else None
      | _ \<Rightarrow> None)"
| "typeof M C \<Gamma> (ONav e A dir) =
     (case (typeof M C \<Gamma> e, find_assoc M A) of
        (Some (TS (SClass c)), Some d) \<Rightarrow>
          if subclass_of M c (ae_class (near_end dir d)) then Some (nav_type (far_end dir d))
          else None
      | _ \<Rightarrow> None)"
| "typeof M C \<Gamma> (OAllInstances c) =
     (if c \<in> set (class_names M) then Some (TC KSet (SClass c)) else None)"
| "typeof M C \<Gamma> (OUn op e) =
     (case typeof M C \<Gamma> e of Some T \<Rightarrow> unop_type op T | None \<Rightarrow> None)"
| "typeof M C \<Gamma> (OBin op a b) =
     (case (typeof M C \<Gamma> a, typeof M C \<Gamma> b) of
        (Some Ta, Some Tb) \<Rightarrow> binop_type op Ta Tb
      | _ \<Rightarrow> None)"
| "typeof M C \<Gamma> (OIter it src x body) =
     (case typeof M C \<Gamma> src of
        Some (TC k s) \<Rightarrow>
          (case typeof M C (\<Gamma>(x \<mapsto> TS s)) body of
             Some Tb \<Rightarrow> iter_type it k s Tb
           | None \<Rightarrow> None)
      | _ \<Rightarrow> None)"

definition inv_wf :: "uml_model \<Rightarrow> oinvariant \<Rightarrow> bool" where
  "inv_wf M I \<longleftrightarrow>
     inv_ctx I \<in> set (class_names M) \<and>
     typeof M (inv_ctx I) Map.empty (inv_body I) = Some TBool"

subsection \<open>Classes whose extent an expression reads\<close>

fun ext_classes :: "oexpr \<Rightarrow> cname list" where
  "ext_classes (OLet x T e b) = ext_classes e @ ext_classes b"
| "ext_classes (OIf c t f) = ext_classes c @ ext_classes t @ ext_classes f"
| "ext_classes (OAttr e ak) = ext_classes e"
| "ext_classes (ONav e A dir) = ext_classes e"
| "ext_classes (OAllInstances c) = [c]"
| "ext_classes (OUn op e) = ext_classes e"
| "ext_classes (OBin op a b) = ext_classes a @ ext_classes b"
| "ext_classes (OIter it src x body) = ext_classes src @ ext_classes body"
| "ext_classes _ = []"

end
