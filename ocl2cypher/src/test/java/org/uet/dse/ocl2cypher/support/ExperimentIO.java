package org.uet.dse.ocl2cypher.support;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.regex.Pattern;
import java.util.stream.Collectors;

/**
 * Input preparation and report writing shared by the opt-in experiment ITs.
 * The CSV and JSON report formats are thesis evidence: change them only
 * together with every consumer of the reports.
 */
public final class ExperimentIO {
    /** The {@code model Name} line of a USE file; group 1 keeps the keyword. */
    public static final Pattern MODEL_DECLARATION = Pattern.compile(
            "(?m)^(\\s*model\\s+)[A-Za-z_][A-Za-z0-9_]*\\s*$");

    private ExperimentIO() {
    }

    /** A generated or rewritten USE/SOIL pair ready for the experiment. */
    public record PreparedInput(Path useFile, Path soilFile) {
    }

    /** One report row; {@link #csv()} renders it with {@link ExperimentIO#csv}. */
    public interface CsvRow {
        String csv();
    }

    public static String fileName(String value) {
        return value.replaceAll("[^A-Za-z0-9._-]", "_");
    }

    public static String safeMessage(Exception error) {
        String message = error.getMessage();
        return message == null ? error.getClass().getName()
                : message.replaceAll("[\\r\\n]+", " ");
    }

    public static String json(String text) {
        return text.replace("\\", "\\\\").replace("\"", "\\\"");
    }

    public static String csv(Object... values) {
        return Arrays.stream(values).map(value -> {
            String text = String.valueOf(value == null ? "" : value);
            return "\"" + text.replace("\"", "\"\"") + "\"";
        }).collect(Collectors.joining(","));
    }

    public static <T extends CsvRow> void writeCsv(Path path, String header,
            List<T> rows) throws IOException {
        List<String> lines = new ArrayList<>();
        lines.add(header);
        rows.stream().map(CsvRow::csv).forEach(lines::add);
        Files.write(path, lines, StandardCharsets.UTF_8);
    }
}
