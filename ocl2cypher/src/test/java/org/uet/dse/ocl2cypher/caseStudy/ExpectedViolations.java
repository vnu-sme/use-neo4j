package org.uet.dse.ocl2cypher.caseStudy;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * Reader for the reviewed {@code expected-violations*.csv} files of the Medical
 * and CarRental case studies: header {@code invariant,ids,classification}, one
 * row per invariant in file order, violated stable ids separated by {@code ;}.
 *
 * <p>The reader is strict: a malformed header or row, a blank line, a blank or
 * duplicate invariant key, an unknown classification or a classification that
 * contradicts its ids ({@code ALL_PASS} with ids, {@code ALL_FAIL} or
 * {@code NON_VACUOUS_MIXED} without) is an {@link IOException}. The Library
 * corpus uses a different, per-snapshot format; see {@link LibraryCorpus}.
 */
final class ExpectedViolations {
    static final String HEADER = "invariant,ids,classification";
    static final Set<String> CLASSIFICATIONS = Set.of("ALL_PASS", "ALL_FAIL", "NON_VACUOUS_MIXED");

    private ExpectedViolations() {
    }

    /** Invariant key to expected violated ids, in file order. */
    static Map<String, Set<String>> read(Path csv) throws IOException {
        return read(csv, CLASSIFICATIONS);
    }

    /** As {@link #read(Path)}, admitting only the given classifications. */
    static Map<String, Set<String>> read(Path csv, Set<String> classifications)
            throws IOException {
        List<String> lines = Files.readAllLines(csv, StandardCharsets.UTF_8);
        if (lines.isEmpty() || !lines.get(0).equals(HEADER)) {
            throw new IOException("Invalid expected-violations header: " + csv);
        }
        Map<String, Set<String>> result = new LinkedHashMap<>();
        for (String line : lines.subList(1, lines.size())) {
            String[] fields = line.split(",", -1);
            if (fields.length != 3 || fields[0].isBlank()) {
                throw new IOException("Invalid expected-violations row: " + line);
            }
            Set<String> ids = fields[1].isEmpty() ? Set.of() : Set.of(fields[1].split(";"));
            String classification = fields[2];
            if (!classifications.contains(classification)) {
                throw new IOException("Unknown expected-violations classification: " + line);
            }
            if (ids.isEmpty() != classification.equals("ALL_PASS")) {
                throw new IOException("Classification contradicts the expected ids: " + line);
            }
            if (result.putIfAbsent(fields[0], ids) != null) {
                throw new IOException("Duplicate expected-violations row: " + fields[0]);
            }
        }
        return result;
    }
}
