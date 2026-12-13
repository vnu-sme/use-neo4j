theory Translation
  imports GraphEncoding OCL_Cypher_Foundations.OclSyntax
begin

section \<open>Translation rules from OCL to Cypher\<close>

text \<open>
  The translation maps OCL undefined to Cypher \<open>null\<close>, Booleans, numbers and
  strings to themselves, an object to its node, and a Set or Bag to a list
  (in some order).  Where Cypher's own semantics of \<open>null\<close> differs from the
  USE semantics of undefined, the rule says so explicitly with CASE,
  \<open>IS NULL\<close> and \<open>coalesce\<close>:

    OCL                          Cypher
    ---------------------------- -----------------------------------------------
    and, or, xor, not            AND, OR, XOR, NOT   (Kleene logic agrees)
    a implies b                  NOT a OR b
    if c then t else f           CASE WHEN c IS NULL THEN null WHEN c THEN t ELSE f END
    a = b  (OclAny)              CASE WHEN a IS NULL THEN b IS NULL
                                      WHEN b IS NULL THEN false ELSE a = b END
    a = b  (Set / Bag)           same guards, element-wise comparison by counting
    a div b, a mod b             CASE WHEN b = 0 THEN null ELSE a / b END  (resp. %)
    e.attr                       e.key(attr)
    e.role  (to-many)            CASE WHEN e IS NULL THEN null
                                      ELSE [(e)-[:T]->(t) | t] END
    e.role  (to-one)             the same list l, then CASE WHEN size(l) = 1 THEN head(l) END
    C.allInstances()             a variable bound to collect(o) of MATCH (o:L(C))
    s->size(), isEmpty, notEmpty size(s), size(s) = 0, size(s) > 0
    s->sum()                     reduce(acc = 0, x IN s | acc + x)
    s->includes(x), excludes     CASE WHEN s IS NULL THEN false ELSE any(y IN s WHERE y ~ x) END
    s->count(x)                  CASE WHEN s IS NULL THEN 0 ELSE size([y IN s WHERE y ~ x]) END
    s->select(x | p)             [x IN s WHERE p]
    s->reject(x | p)             [x IN s WHERE NOT coalesce(p, false)]
    s->collect(x | e)            [x IN s | e]
    s->forAll(x | p)             all(x IN s WHERE coalesce(p, false))
    s->exists(x | p)             any(x IN s WHERE coalesce(p, false))
    let x = e in b               head([x IN [e] | b])

  where \<open>y ~ x\<close> is the null-aware equality of the \<open>=\<close> rule.  A value used
  twice is bound once with \<open>head([v IN [e] | body])\<close>.

  Variable names: OCL variable \<open>x\<close> becomes \<open>v_x\<close>, \<open>self\<close> stays \<open>self\<close>, the
  extent of class \<open>C\<close> is \<open>c_C\<close>, and every generated variable starts with an
  underscore, so generated names never capture an OCL variable.  A
  serializer later quotes names with backticks.

  The validation query of an invariant (context \<open>C\<close>, body \<open>b\<close>) is

    OPTIONAL MATCH (_o:L(C1)) WITH collect(_o) AS c_C1
    OPTIONAL MATCH (_o:L(C2)) WITH c_C1, collect(_o) AS c_C2
    ...
    MATCH (self:L(C)) WHERE NOT coalesce(tr(b), false)
    RETURN DISTINCT self.id AS violation

  where C1, C2, ... are the classes whose extent \<open>b\<close> reads.
\<close>

subsection \<open>Names\<close>

definition vn :: "vname \<Rightarrow> vname" where "vn x = ''v_'' @ x"
definition extv :: "cname \<Rightarrow> vname" where "extv C = ''c_'' @ C"
abbreviation selfv :: vname where "selfv \<equiv> ''self''"

text \<open>Generated names.\<close>
abbreviation "gC \<equiv> ''_c''"
abbreviation "gS \<equiv> ''_s''"
abbreviation "gT \<equiv> ''_t''"
abbreviation "gN \<equiv> ''_n''"
abbreviation "gA \<equiv> ''_a''"
abbreviation "gB \<equiv> ''_b''"
abbreviation "gX \<equiv> ''_x''"
abbreviation "gY \<equiv> ''_y''"
abbreviation "gAcc \<equiv> ''_acc''"
abbreviation "gO \<equiv> ''_o''"

subsection \<open>Building blocks\<close>

definition bind :: "vname \<Rightarrow> cexpr \<Rightarrow> cexpr \<Rightarrow> cexpr" where
  "bind v a body = EFun FHead [EListComp v (EList [a]) None (Some body)]"

definition coalesce_false :: "cexpr \<Rightarrow> cexpr" where
  "coalesce_false e = EFun FCoalesce [e, EFalse]"

definition size_of :: "cexpr \<Rightarrow> cexpr" where
  "size_of e = EFun FSize [e]"

definition int_lit :: "int \<Rightarrow> cexpr" where
  "int_lit i = ELit (LInt i)"

text \<open>Null-aware equality of two variables (USE: undefined = undefined).\<close>

definition eqv :: "vname \<Rightarrow> vname \<Rightarrow> cexpr" where
  "eqv a b =
     ECase [(EIsNull (EVar a), EIsNull (EVar b)), (EIsNull (EVar b), EFalse)]
           (Some (EBin XEq (EVar a) (EVar b)))"

text \<open>Set and Bag equality of the lists bound to \<open>_a\<close> and \<open>_b\<close>.\<close>

definition set_eq_c :: cexpr where
  "set_eq_c =
     EQuant QAll gX (EBin XAdd (EVar gA) (EVar gB))
       (EBin XEq (EQuant QAny gY (EVar gA) (eqv gX gY)) (EQuant QAny gY (EVar gB) (eqv gX gY)))"

definition count_in :: "vname \<Rightarrow> vname \<Rightarrow> cexpr" where
  "count_in l x = size_of (EListComp gY (EVar l) (Some (eqv x gY)) None)"

definition bag_eq_c :: cexpr where
  "bag_eq_c =
     EQuant QAll gX (EBin XAdd (EVar gA) (EVar gB)) (EBin XEq (count_in gA gX) (count_in gB gX))"

primrec eq_body :: "eqkind \<Rightarrow> cexpr" where
  "eq_body EqVal = EBin XEq (EVar gA) (EVar gB)"
| "eq_body EqSet = set_eq_c"
| "eq_body EqBag = bag_eq_c"

definition tr_eq :: "eqkind \<Rightarrow> cexpr \<Rightarrow> cexpr \<Rightarrow> cexpr" where
  "tr_eq k a b =
     bind gA a (bind gB b
       (ECase [(EIsNull (EVar gA), EIsNull (EVar gB)), (EIsNull (EVar gB), EFalse)]
              (Some (eq_body k))))"

definition tr_divmod :: "cbinop \<Rightarrow> cexpr \<Rightarrow> cexpr \<Rightarrow> cexpr" where
  "tr_divmod op a b =
     bind gB b (ECase [(EBin XEq (EVar gB) (int_lit 0), ENullE)] (Some (EBin op a (EVar gB))))"

definition tr_member :: "cexpr \<Rightarrow> cexpr \<Rightarrow> cexpr \<Rightarrow> cexpr \<Rightarrow> cexpr" where
  "tr_member dflt body a b =
     bind gA a (bind gB b (ECase [(EIsNull (EVar gA), dflt)] (Some body)))"

primrec tr_un :: "unop \<Rightarrow> cexpr \<Rightarrow> cexpr" where
  "tr_un UNot e = ENot e"
| "tr_un UNeg e = ENeg e"
| "tr_un UIsUndef e = EIsNull e"
| "tr_un USize e = size_of e"
| "tr_un UIsEmpty e = EBin XEq (size_of e) (int_lit 0)"
| "tr_un UNotEmpty e = EBin XGt (size_of e) (int_lit 0)"
| "tr_un USum e = EReduce gAcc (int_lit 0) gX e (EBin XAdd (EVar gAcc) (EVar gX))"

primrec tr_bin :: "binop \<Rightarrow> cexpr \<Rightarrow> cexpr \<Rightarrow> cexpr" where
  "tr_bin BAnd a b = EBin XAnd a b"
| "tr_bin BOr a b = EBin XOr a b"
| "tr_bin BXor a b = EBin XXor a b"
| "tr_bin BImplies a b = EBin XOr (ENot a) b"
| "tr_bin (BEq k) a b = tr_eq k a b"
| "tr_bin (BNeq k) a b = ENot (tr_eq k a b)"
| "tr_bin BLt a b = EBin XLt a b"
| "tr_bin BLe a b = EBin XLe a b"
| "tr_bin BGt a b = EBin XGt a b"
| "tr_bin BGe a b = EBin XGe a b"
| "tr_bin BAdd a b = EBin XAdd a b"
| "tr_bin BSub a b = EBin XSub a b"
| "tr_bin BMul a b = EBin XMul a b"
| "tr_bin BDiv a b = tr_divmod XDiv a b"
| "tr_bin BMod a b = tr_divmod XMod a b"
| "tr_bin BIncludes a b = tr_member EFalse (EQuant QAny gX (EVar gA) (eqv gX gB)) a b"
| "tr_bin BExcludes a b = tr_member EFalse (EQuant QNone gX (EVar gA) (eqv gX gB)) a b"
| "tr_bin BCount a b = tr_member (int_lit 0) (count_in gA gB) a b"

primrec tr_iter :: "iter \<Rightarrow> vname \<Rightarrow> cexpr \<Rightarrow> cexpr \<Rightarrow> cexpr" where
  "tr_iter ISelect x s p = EListComp x s (Some p) None"
| "tr_iter IReject x s p = EListComp x s (Some (ENot (coalesce_false p))) None"
| "tr_iter ICollect x s p = EListComp x s None (Some p)"
| "tr_iter IForAll x s p = EQuant QAll x s (coalesce_false p)"
| "tr_iter IExists x s p = EQuant QAny x s (coalesce_false p)"

text \<open>Navigation pattern \<open>(_s)-[:T]->(_t)\<close> or \<open>(_s)&lt;-[:T]-(_t)\<close>: the physical
  direction is the logical one when the association is stored forward.\<close>

definition nav_dir :: "rep_spec \<Rightarrow> assoc_name \<Rightarrow> navdir \<Rightarrow> dir" where
  "nav_dir \<Sigma> A d = (if rs_forward \<Sigma> A = (d = L2R) then DOut else DIn)"

definition nav_pat :: "rep_spec \<Rightarrow> assoc_name \<Rightarrow> navdir \<Rightarrow> ppat" where
  "nav_pat \<Sigma> A d =
     PPat (NPat (Some gS) []) [(RPat None [rs_rel_type \<Sigma> A] (nav_dir \<Sigma> A d), NPat (Some gT) [])]"

definition nav_list :: "rep_spec \<Rightarrow> assoc_name \<Rightarrow> navdir \<Rightarrow> cexpr \<Rightarrow> cexpr" where
  "nav_list \<Sigma> A d e =
     bind gS e (ECase [(EIsNull (EVar gS), ENullE)] (Some (EPatComp (nav_pat \<Sigma> A d) None (EVar gT))))"

definition to_one :: "cexpr \<Rightarrow> cexpr" where
  "to_one l =
     bind gN l (ECase [(EBin XEq (size_of (EVar gN)) (int_lit 1), EFun FHead [EVar gN])] None)"

subsection \<open>Expressions\<close>

primrec tr :: "rep_spec \<Rightarrow> uml_model \<Rightarrow> oexpr \<Rightarrow> cexpr" where
  "tr \<Sigma> M (OBoolLit b) = ELit (LBool b)"
| "tr \<Sigma> M (OIntLit i) = ELit (LInt i)"
| "tr \<Sigma> M (ORealLit r) = ELit (LFloat r)"
| "tr \<Sigma> M (OStrLit s) = ELit (LStr s)"
| "tr \<Sigma> M OSelf = EVar selfv"
| "tr \<Sigma> M (OVar x) = EVar (vn x)"
| "tr \<Sigma> M (OLet x T e b) = bind (vn x) (tr \<Sigma> M e) (tr \<Sigma> M b)"
| "tr \<Sigma> M (OIf c t f) =
     bind gC (tr \<Sigma> M c)
       (ECase [(EIsNull (EVar gC), ENullE), (EVar gC, tr \<Sigma> M t)] (Some (tr \<Sigma> M f)))"
| "tr \<Sigma> M (OAttr e ak) = EProp (tr \<Sigma> M e) (rs_attr_key \<Sigma> ak)"
| "tr \<Sigma> M (ONav e A d) =
     (case find_assoc M A of
        None \<Rightarrow> ENullE
      | Some ad \<Rightarrow>
          if upper_le_one (ae_upper (far_end d ad)) then to_one (nav_list \<Sigma> A d (tr \<Sigma> M e))
          else nav_list \<Sigma> A d (tr \<Sigma> M e))"
| "tr \<Sigma> M (OAllInstances C) = EVar (extv C)"
| "tr \<Sigma> M (OUn op e) = tr_un op (tr \<Sigma> M e)"
| "tr \<Sigma> M (OBin op a b) = tr_bin op (tr \<Sigma> M a) (tr \<Sigma> M b)"
| "tr \<Sigma> M (OIter it s x b) = tr_iter it (vn x) (tr \<Sigma> M s) (tr \<Sigma> M b)"

subsection \<open>The validation query\<close>

fun preamble :: "rep_spec \<Rightarrow> cname list \<Rightarrow> cname list \<Rightarrow> clause list" where
  "preamble \<Sigma> prev [] = []"
| "preamble \<Sigma> prev (C # Cs) =
     [CMatch True [PPat (NPat (Some gO) [rs_label \<Sigma> C]) []] None,
      CWith False (map (\<lambda>D. IExpr (EVar (extv D)) (extv D)) prev @
                   [IAgg ACollect False (EVar gO) (extv C)]) None]
     @ preamble \<Sigma> (prev @ [C]) Cs"

abbreviation violation_col :: vname where "violation_col \<equiv> ''violation''"

definition violation_query :: "rep_spec \<Rightarrow> uml_model \<Rightarrow> oinvariant \<Rightarrow> query" where
  "violation_query \<Sigma> M I =
     Query
       (preamble \<Sigma> [] (remdups (ext_classes (inv_body I))) @
        [CMatch False [PPat (NPat (Some selfv) [rs_label \<Sigma> (inv_ctx I)]) []]
                (Some (ENot (coalesce_false (tr \<Sigma> M (inv_body I)))))])
       True
       [IExpr (EProp (EVar selfv) (rs_id_key \<Sigma>)) violation_col]"

text \<open>The compiler: it rejects invariants that are not well-typed.\<close>

definition compile :: "rep_spec \<Rightarrow> uml_model \<Rightarrow> oinvariant \<Rightarrow> query option" where
  "compile \<Sigma> M I = (if inv_wf M I then Some (violation_query \<Sigma> M I) else None)"

end
