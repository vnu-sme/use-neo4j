package org.uet.dse.ocl2cypher.execution;

import java.nio.file.Path;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.Map;
import java.util.Set;

import org.tzi.use.uml.mm.MClassInvariant;
import org.tzi.use.uml.ocl.expr.Evaluator;
import org.tzi.use.uml.ocl.value.BooleanValue;
import org.tzi.use.uml.ocl.value.Value;
import org.tzi.use.uml.ocl.value.VarBindings;
import org.tzi.use.uml.sys.MObject;
import org.tzi.use.uml.sys.MSystem;
import org.uet.dse.ocl2cypher.input.use.UseSoilInputAdapter;

/**
 * Production bridge to USE's own parser, SOIL runtime and OCL evaluator. The USE
 * state is built exactly as the input loader builds it, so object names agree
 * with the ids the generated Cypher returns.
 */
public final class UseEvaluationAdapter {

    private UseEvaluationAdapter() {
    }

    /** Evaluate invariants already declared in the USE model. */
    public static Result evaluate(Path modelFile, Path soilFile) throws Exception {
        return evaluate(modelFile, null, soilFile);
    }

    /** Evaluate the model's invariants plus an optional external invariant file. */
    public static Result evaluate(Path modelFile, Path invariantFile, Path soilFile)
            throws Exception {
        MSystem system = UseSoilInputAdapter.useSystem(modelFile, invariantFile, soilFile);
        Map<String, Set<String>> violations = new LinkedHashMap<>();
        int objectEvaluations = 0;
        for (MClassInvariant invariant : system.model().classInvariants()) {
            Set<String> ids = new LinkedHashSet<>();
            for (MObject object : system.state().objectsOfClassAndSubClasses(invariant.cls())) {
                objectEvaluations++;
                VarBindings bindings = new VarBindings(system.varBindings());
                bindings.push("self", object.value());
                Value value = new Evaluator().eval(
                        invariant.bodyExpression(), system.state(), bindings);
                if (value.isUndefined()
                        || value instanceof BooleanValue booleanValue && !booleanValue.value()) {
                    ids.add(object.name());
                } else if (!(value instanceof BooleanValue)) {
                    throw new IllegalStateException("USE invariant "
                            + invariant.qualifiedName() + " returned non-Boolean value "
                            + value + " : " + value.type());
                }
            }
            if (violations.putIfAbsent(invariant.qualifiedName(),
                    Collections.unmodifiableSet(ids)) != null) {
                throw new IllegalStateException("duplicate USE invariant key: "
                        + invariant.qualifiedName());
            }
        }
        return new Result(Collections.unmodifiableMap(violations), objectEvaluations);
    }

    public record Result(Map<String, Set<String>> violations, int objectEvaluations) {
        /** Resolve one invariant by exact qualified name or unique simple name. */
        public Set<String> violationsFor(String name) {
            Set<String> exact = violations.get(name);
            if (exact != null) return exact;
            var matches = violations.entrySet().stream()
                    .filter(entry -> entry.getKey().endsWith("::" + name))
                    .toList();
            if (matches.size() != 1) {
                throw new IllegalArgumentException(matches.isEmpty()
                        ? "USE invariant not found: " + name
                        : "ambiguous USE invariant name: " + name);
            }
            return matches.get(0).getValue();
        }
    }
}
