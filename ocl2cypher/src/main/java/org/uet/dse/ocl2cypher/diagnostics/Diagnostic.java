package org.uet.dse.ocl2cypher.diagnostics;

import java.util.Objects;
import java.util.Optional;

/**
 * A compiler error with a code, stage, message and optional source/cause metadata.
 *
 * <p>A diagnostic is compiler data. It is never a runtime OCL value and is
 * never converted into a typed bottom (invariant 2 of Rule 08).
 */
public final class Diagnostic {

    private final String code;
    private final Stage stage;
    private final String message;
    private final String sourceId;
    private final SourceSpan sourceSpan;
    private final String causeCode;

    private Diagnostic(Builder b) {
        this.code = Objects.requireNonNull(b.code, "diagnostic code");
        this.stage = Objects.requireNonNull(b.stage, "diagnostic stage");
        this.message = Objects.requireNonNull(b.message, "diagnostic message");
        this.sourceId = b.sourceId;
        this.sourceSpan = b.sourceSpan;
        this.causeCode = b.causeCode;
    }

    public static Builder builder(String code, Stage stage, String message) {
        return new Builder(code, stage, message);
    }

    /** Convenience for a plain error with no location data. */
    public static Diagnostic error(Stage stage, String code, String message) {
        return builder(code, stage, message).build();
    }

    public String code() {
        return code;
    }

    public Stage stage() {
        return stage;
    }

    public String message() {
        return message;
    }

    public Optional<String> sourceId() {
        return Optional.ofNullable(sourceId);
    }

    public Optional<SourceSpan> sourceSpan() {
        return Optional.ofNullable(sourceSpan);
    }

    public Optional<String> causeCode() {
        return Optional.ofNullable(causeCode);
    }

    @Override
    public String toString() {
        StringBuilder s = new StringBuilder();
        s.append("ERROR ").append(stage).append(' ').append(code).append(": ");
        s.append(message);
        if (sourceSpan != null && sourceSpan.isKnown()) {
            s.append(" at ").append(sourceSpan);
        }
        if (causeCode != null) {
            s.append(" (caused by ").append(causeCode).append(')');
        }
        return s.toString();
    }

    public static final class Builder {
        private final String code;
        private final Stage stage;
        private final String message;
        private String sourceId;
        private SourceSpan sourceSpan;
        private String causeCode;

        private Builder(String code, Stage stage, String message) {
            this.code = code;
            this.stage = stage;
            this.message = message;
        }

        public Builder sourceId(String id) {
            this.sourceId = id;
            return this;
        }

        public Builder span(SourceSpan span) {
            this.sourceSpan = span;
            return this;
        }

        public Builder cause(String cause) {
            this.causeCode = cause;
            return this;
        }

        public Diagnostic build() {
            return new Diagnostic(this);
        }
    }
}
