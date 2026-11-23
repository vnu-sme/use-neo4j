theory OclSourceSemantics
  imports Semantics
begin

section \<open>Direct evaluation of the source OCL AST\<close>

text \<open>
  The source evaluator recurses over ocl_expr. It neither constructs Core
  expressions nor calls resolve_expr, front or eval_core. Static declaration
  lookup and the published USE-profile value operations are shared semantic
  infrastructure. A type environment identifies the declaration of a property
  and the element type bound by an iterator; a separate value environment
  implements lexical scope. Ill-typed static lookups yield SUndefined.
\<close>

definition ocl_eval_collection ::
  "ocl_type option \<Rightarrow> sem_value \<Rightarrow>
   (ocl_type \<Rightarrow> sem_value \<Rightarrow> sem_value) \<Rightarrow>
   (sem_value list \<Rightarrow> (sem_value \<Rightarrow> sem_value) \<Rightarrow> sem_value) \<Rightarrow>
   sem_value" where
  "ocl_eval_collection T source body combine =
    (case T of
       Some (OTSet t) \<Rightarrow>
         (case source of SCollection xs \<Rightarrow> combine xs (body t) | _ \<Rightarrow> SUndefined)
     | Some (OTBag t) \<Rightarrow>
         (case source of SCollection xs \<Rightarrow> combine xs (body t) | _ \<Rightarrow> SUndefined)
     | _ \<Rightarrow> SUndefined)"

primrec eval_ocl ::
  "ocl_model \<Rightarrow> cname \<Rightarrow> type_env \<Rightarrow>
   (oid \<Rightarrow> cname \<times> aname \<Rightarrow> sem_value) \<Rightarrow>
   (oid \<Rightarrow> nav_ref \<Rightarrow> collection_kind \<Rightarrow> sem_value list) \<Rightarrow>
   (cname \<Rightarrow> sem_value list) \<Rightarrow>
   oid \<Rightarrow> sem_env \<Rightarrow> ocl_expr \<Rightarrow> sem_value" where
  "eval_ocl M C \<Gamma> A N X s \<rho> (OBool b) = SBool b"
| "eval_ocl M C \<Gamma> A N X s \<rho> (OInt i) = SInt i"
| "eval_ocl M C \<Gamma> A N X s \<rho> (OReal r) = SReal r"
| "eval_ocl M C \<Gamma> A N X s \<rho> (OString x) = SString x"
| "eval_ocl M C \<Gamma> A N X s \<rho> OSelf = SObject s"
| "eval_ocl M C \<Gamma> A N X s \<rho> (OVar x) = sem_lookup \<rho> x"
| "eval_ocl M C \<Gamma> A N X s \<rho> (OLet x e body) =
    (case infer_type M C \<Gamma> e of
       Some t \<Rightarrow> eval_ocl M C ((x,t)#\<Gamma>) A N X s
         ((x,eval_ocl M C \<Gamma> A N X s \<rho> e)#\<rho>) body
     | None \<Rightarrow> SUndefined)"
| "eval_ocl M C \<Gamma> A N X s \<rho> (OIf c t e) =
    (case eval_ocl M C \<Gamma> A N X s \<rho> c of
       SBool True \<Rightarrow> eval_ocl M C \<Gamma> A N X s \<rho> t
     | SBool False \<Rightarrow> eval_ocl M C \<Gamma> A N X s \<rho> e
     | _ \<Rightarrow> SUndefined)"
| "eval_ocl M C \<Gamma> A N X s \<rho> (OAttr e a) =
    (case infer_type M C \<Gamma> e of
       Some (OTObject c) \<Rightarrow>
         (if attribute_resolves M c a then
            (case eval_ocl M C \<Gamma> A N X s \<rho> e of
               SObject i \<Rightarrow> A i (attr_key_of (resolved_attribute M c a))
             | _ \<Rightarrow> SUndefined)
          else SUndefined)
     | _ \<Rightarrow> SUndefined)"
| "eval_ocl M C \<Gamma> A N X s \<rho> (ONav e r) =
    (case infer_type M C \<Gamma> e of
       Some (OTObject c) \<Rightarrow>
         (if navigation_resolves M c r then
            (case eval_ocl M C \<Gamma> A N X s \<rho> e of
               SObject i \<Rightarrow>
                 (let n = resolved_navigation M c r in
                  if upper_is_one (nav_target_mult n) then
                    (case N i n CKSet of [v] \<Rightarrow> v | _ \<Rightarrow> SUndefined)
                  else SCollection (N i n (if nav_target_unique n then CKSet else CKBag)))
             | _ \<Rightarrow> SUndefined)
          else SUndefined)
     | _ \<Rightarrow> SUndefined)"
| "eval_ocl M C \<Gamma> A N X s \<rho> (OAllInstances c) =
    (if c \<in> class_names M then SCollection (X c) else SUndefined)"
| "eval_ocl M C \<Gamma> A N X s \<rho> (OUnary op e) =
    sem_unary op (eval_ocl M C \<Gamma> A N X s \<rho> e)"
| "eval_ocl M C \<Gamma> A N X s \<rho> (OBinary op a b) =
    sem_binary op (eval_ocl M C \<Gamma> A N X s \<rho> a)
                  (eval_ocl M C \<Gamma> A N X s \<rho> b)"
| "eval_ocl M C \<Gamma> A N X s \<rho> (OSelect src x body) =
    ocl_eval_collection (infer_type M C \<Gamma> src) (eval_ocl M C \<Gamma> A N X s \<rho> src)
      (\<lambda>t v. eval_ocl M C ((x,t)#\<Gamma>) A N X s ((x,v)#\<rho>) body)
      (\<lambda>xs f. SCollection (sem_select xs f))"
| "eval_ocl M C \<Gamma> A N X s \<rho> (OReject src x body) =
    ocl_eval_collection (infer_type M C \<Gamma> src) (eval_ocl M C \<Gamma> A N X s \<rho> src)
      (\<lambda>t v. eval_ocl M C ((x,t)#\<Gamma>) A N X s ((x,v)#\<rho>) body)
      (\<lambda>xs f. SCollection (sem_reject xs f))"
| "eval_ocl M C \<Gamma> A N X s \<rho> (OCollect src x body) =
    ocl_eval_collection (infer_type M C \<Gamma> src) (eval_ocl M C \<Gamma> A N X s \<rho> src)
      (\<lambda>t v. eval_ocl M C ((x,t)#\<Gamma>) A N X s ((x,v)#\<rho>) body)
      (\<lambda>xs f. SCollection (map f xs))"
| "eval_ocl M C \<Gamma> A N X s \<rho> (OForAll src x body) =
    ocl_eval_collection (infer_type M C \<Gamma> src) (eval_ocl M C \<Gamma> A N X s \<rho> src)
      (\<lambda>t v. eval_ocl M C ((x,t)#\<Gamma>) A N X s ((x,v)#\<rho>) body) sem_forall"
| "eval_ocl M C \<Gamma> A N X s \<rho> (OExists src x body) =
    ocl_eval_collection (infer_type M C \<Gamma> src) (eval_ocl M C \<Gamma> A N X s \<rho> src)
      (\<lambda>t v. eval_ocl M C ((x,t)#\<Gamma>) A N X s ((x,v)#\<rho>) body) sem_exists"

definition ocl_source_violations ::
  "ocl_model \<Rightarrow>
   (oid \<Rightarrow> cname \<times> aname \<Rightarrow> sem_value) \<Rightarrow>
   (oid \<Rightarrow> nav_ref \<Rightarrow> collection_kind \<Rightarrow> sem_value list) \<Rightarrow>
   (cname \<Rightarrow> sem_value list) \<Rightarrow> ocl_invariant \<Rightarrow> oid set \<Rightarrow> oid set" where
  "ocl_source_violations M A N X I context =
    {i \<in> context. eval_ocl M (inv_context I) [] A N X i [] (inv_body I) \<noteq> SBool True}"

end
