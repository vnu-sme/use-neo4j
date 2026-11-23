package org.uet.dse.ocl2cypher.qcyp;

import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Objects;
import java.util.Set;
import org.uet.dse.ocl2cypher.core.CoreInvariant;
import org.uet.dse.ocl2cypher.diagnostics.Diagnostic;
import org.uet.dse.ocl2cypher.diagnostics.Result;
import org.uet.dse.ocl2cypher.diagnostics.Stage;

/** Ordered, all-or-nothing Core-unit to Q-query batch boundary ({@code T_model}). */
public final class QBatchTranslator {
    private QBatchTranslator() {
    }

    /** A source-owned unit identity; identity is distinct from an optional invariant name. */
    public record BatchUnit(String unitId, CoreInvariant unit) {
        public BatchUnit {
            if (unitId == null || unitId.isBlank()) {
                throw new IllegalArgumentException("batch unit ID must be non-blank");
            }
            Objects.requireNonNull(unit, "batch Core unit");
        }
    }

    /** One successful query paired with the exact source unit that produced it. */
    public record BatchEntry(String unitId, QQuery query) {
        public BatchEntry {
            Objects.requireNonNull(unitId, "batch result unit ID");
            Objects.requireNonNull(query, "batch result query");
        }
    }

    /**
     * Translates in source-list order and publishes no query list unless every unit succeeds.
     */
    public static Result<List<BatchEntry>> translate(
            List<BatchUnit> units) {
        if (units == null) {
            return failure("T_BATCH_UNIT", "units must be present");
        }
        List<BatchUnit> checkedUnits = new ArrayList<>(units.size());
        for (BatchUnit unit : units) {
            if (unit == null) {
                return failure("T_BATCH_UNIT", "batch contains a null unit");
            }
            checkedUnits.add(unit);
        }
        List<BatchUnit> sourceUnits = List.copyOf(checkedUnits);
        Set<String> identities = new HashSet<>();
        for (BatchUnit unit : sourceUnits) {
            if (!identities.add(unit.unitId())) {
                return failure("T_DUPLICATE_UNIT_ID",
                        "duplicate batch unit ID: " + unit.unitId());
            }
        }
        List<BatchEntry> pending = new ArrayList<>(sourceUnits.size());
        for (BatchUnit source : sourceUnits) {
            Result<QQuery> translated = QCypTranslator.translate(source.unit());
            if (translated.isFailure()) {
                return Result.failure(attachUnit(source.unitId(), translated.diagnostics()));
            }
            pending.add(new BatchEntry(source.unitId(), translated.value()));
        }
        return Result.success(List.copyOf(pending));
    }

    private static List<Diagnostic> attachUnit(String unitId, List<Diagnostic> diagnostics) {
        List<Diagnostic> attached = new ArrayList<>(diagnostics.size());
        for (Diagnostic diagnostic : diagnostics) {
            Diagnostic.Builder copy = Diagnostic.builder(
                            diagnostic.code(), diagnostic.stage(), diagnostic.message())
                    .sourceId(unitId);
            diagnostic.sourceSpan().ifPresent(copy::span);
            diagnostic.causeCode().ifPresent(copy::cause);
            attached.add(copy.build());
        }
        return List.copyOf(attached);
    }

    private static <T> Result<T> failure(String code, String message) {
        return Result.failure(Stage.T_G, code, message);
    }
}
