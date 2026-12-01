package org.uet.dse.ocl2cypher.frontend;

import org.uet.dse.ocl2cypher.diagnostics.*;

/** Frontend diagnostics are E_SM errors carried by a {@link DiagnosticException}. */
final class FrontendError {
    private FrontendError() {
    }

    static DiagnosticException error(String code, String message, SourceSpan span) {
        return new DiagnosticException(Diagnostic.builder(code, Stage.E_SM, message)
                .span(span)
                .build());
    }
}
