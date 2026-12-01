package org.uet.dse.ocl2cypher.diagnostics;

import java.util.Objects;

/**
 * Stackless carrier of one diagnostic: thrown inside a compilation stage and
 * turned back into a failed {@link Result} at that stage's boundary.
 */
public final class DiagnosticException extends RuntimeException {
    private final Diagnostic diagnostic;

    public DiagnosticException(Diagnostic diagnostic) {
        super(diagnostic.toString(), null, false, false);
        this.diagnostic = Objects.requireNonNull(diagnostic, "diagnostic");
    }

    public Diagnostic diagnostic() {
        return diagnostic;
    }
}
