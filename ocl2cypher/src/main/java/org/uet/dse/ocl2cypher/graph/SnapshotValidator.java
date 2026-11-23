package org.uet.dse.ocl2cypher.graph;

import java.util.*;
import org.uet.dse.ocl2cypher.diagnostics.Result;
import org.uet.dse.ocl2cypher.diagnostics.Stage;
import org.uet.dse.ocl2cypher.runtime.OclEquality;
import org.uet.dse.ocl2cypher.runtime.OclValue;
import org.uet.dse.ocl2cypher.source.model.*;

/** Source-only constraints supplementing the local input checks in GraphBuilder. */
final class SnapshotValidator {
    private SnapshotValidator() { }

    /** Called before publishing a build, after its codec and endpoint checks succeeded. */
    static Result<Boolean> check(SchemaModel schema, Snapshot snapshot) {
        try {
            if (schema.modelKey().isBlank()) {
                return failure("G_MODEL_SCOPE", "modelKey must not be blank");
            }
            for (var object : snapshot.objects()) {
                for (var slot : snapshot.attributeSlots(object.stableId()).entrySet()) {
                    var declared = GraphObservation.nearestAttribute(schema,
                            object.dynamicClassKey(), slot.getKey());
                    if (declared == null) {
                        return failure("VALIDREP_UNKNOWN_SLOT", "unknown slot "
                                + object.stableId() + "." + slot.getKey());
                    }
                    if (!slot.getValue().type().equals(declared.declaredType())) {
                        return failure("VALIDREP_SLOT_TYPE", "slot type mismatch for "
                                + object.stableId() + "." + slot.getKey());
                    }
                    long declarations = schema.attributes().stream()
                            .filter(attribute -> attribute.name().equals(slot.getKey())
                                    && schema.conforms(object.dynamicClassKey(), attribute.ownerClassKey()))
                            .count();
                    if (declarations > 1) {
                        return failure("VALIDREP_GHOST_SLOT", "source and graph slot counts differ");
                    }
                }
            }
            for (var link : snapshot.links()) {
                var association = resolveAssociation(schema, link.associationName);
                if (!schema.conforms(snapshot.object(link.sourceStableId).dynamicClassKey(),
                            association.sourceClassKey())
                        || !schema.conforms(snapshot.object(link.targetStableId).dynamicClassKey(),
                            association.targetClassKey())) {
                    return failure("VALIDREP_LINK_TYPE", "link endpoints do not conform to "
                            + association.name());
                }
                var source = checkQualifiers(association, association.sourceEndQualifiers(),
                        link.qualifierValuesForEnd(association, true));
                if (source.isFailure()) return source;
                var target = checkQualifiers(association, association.targetEndQualifiers(),
                        link.qualifierValuesForEnd(association, false));
                if (target.isFailure()) return target;
            }
            return checkMultiplicity(schema, snapshot);
        } catch (GraphValueCodec.CodecException error) {
            return failure(error.code(), error.getMessage());
        } catch (RuntimeException error) {
            return failure("VALIDREP_OBSERVER_FAILURE", error.getMessage());
        }
    }

    // Carrier, reference, bottom and arity checks already ran while encoding these qualifiers.
    private static Result<Boolean> checkQualifiers(UmlAssociation association,
            List<UmlQualifier> declarations, List<QualifierValue> values) {
        for (int index = 0; index < values.size(); index++) {
            var declaration = declarations.get(index);
            var stored = values.get(index);
            if (!declaration.name().equals(stored.name())) {
                return failure("VALIDREP_QUALIFIER_NAME",
                        "qualifier name differs for " + association.name());
            }
            var value = (OclValue) stored.value();
            if (declaration.finiteDomainComplete()
                    && declaration.finiteDomain().stream().noneMatch(domainValue ->
                            OclEquality.equal(domainValue, value) == OclEquality.BoolKind.TRUE)) {
                return failure("VALIDREP_QUALIFIER_DOMAIN",
                        "qualifier value is outside the declared finite domain for "
                                + association.name() + "." + declaration.name());
            }
        }
        return Result.success(Boolean.TRUE);
    }

    /** Check UML end bounds on the observed link occurrence multiset. */
    private static Result<Boolean> checkMultiplicity(SchemaModel sm, Snapshot sn) {
        for (UmlAssociation assoc : sm.associations()) {
            Map<Group, Integer> outgoing = new HashMap<>();
            Map<Group, Integer> incoming = new HashMap<>();
            Map<Group, Set<String>> uniqueTargets = new HashMap<>();
            for (Snapshot.LinkDef link : sn.links()) {
                UmlAssociation actual = resolveAssociation(sm, link.associationName);
                if (actual == null || !actual.key().equals(assoc.key())) {
                    continue;
                }
                Group out = new Group(link.sourceStableId,
                        qualifierPayloadsForEnd(assoc, link, false));
                Group in = new Group(link.targetStableId,
                        qualifierPayloadsForEnd(assoc, link, true));
                increment(outgoing, out);
                increment(incoming, in);
                if (assoc.isUnique()
                        && !uniqueTargets.computeIfAbsent(out, k -> new LinkedHashSet<>())
                                .add(link.targetStableId)) {
                    return failure("VALIDREP_SET_DUPLICATE",
                            "duplicate target occurrence in unique association " + assoc.name());
                }
            }

            Result<Boolean> outgoingBounds = checkDirectionMultiplicity(sm, sn, assoc,
                    outgoing, assoc.sourceClassKey(), assoc.targetEndQualifiers(),
                    assoc.targetLower(), assoc.targetUpper(), "target");
            if (outgoingBounds.isFailure()) return outgoingBounds;
            Result<Boolean> incomingBounds = checkDirectionMultiplicity(sm, sn, assoc,
                    incoming, assoc.targetClassKey(), assoc.sourceEndQualifiers(),
                    assoc.sourceLower(), assoc.sourceUpper(), "source");
            if (incomingBounds.isFailure()) return incomingBounds;
        }
        return Result.success(Boolean.TRUE);
    }

    private static Result<Boolean> checkDirectionMultiplicity(
            SchemaModel sm, Snapshot sn, UmlAssociation association,
            Map<Group, Integer> groups, String endpointClassKey,
            List<UmlQualifier> qualifiers, int lower, int upper, String endName) {
        if (qualifiers.isEmpty()) {
            for (Snapshot.ObjectDef endpoint : sn.objects()) {
                if (!sm.conforms(endpoint.dynamicClassKey(), endpointClassKey)) continue;
                Result<Boolean> result = bound(groups.getOrDefault(
                                new Group(endpoint.stableId(), List.of()), 0),
                        lower, upper, association.name(), endName);
                if (result.isFailure()) return result;
            }
            return Result.success(Boolean.TRUE);
        }
        boolean finiteDomainKnown = qualifiers.stream()
                .allMatch(UmlQualifier::finiteDomainComplete);
        if (!finiteDomainKnown && lower > 0) {
            return failure("VALIDREP_QUALIFIER_DOMAIN_REQUIRED",
                    "cannot check positive lower multiplicity of qualified " + endName
                            + " end of " + association.name()
                            + " without complete finite qualifier domains");
        }
        for (Map.Entry<Group, Integer> entry : groups.entrySet()) {
            Result<Boolean> result = bound(entry.getValue(), lower, upper,
                    association.name(), endName + "/qualifier");
            if (result.isFailure()) return result;
        }
        if (!finiteDomainKnown) return Result.success(Boolean.TRUE);
        List<List<String>> keys = qualifierKeys(qualifiers);
        if (keys.isEmpty() && lower > 0) {
            return failure("VALIDREP_MULTIPLICITY",
                    "positive lower multiplicity on " + association.name() + " "
                            + endName + " end is impossible with an empty qualifier domain");
        }
        for (Snapshot.ObjectDef endpoint : sn.objects()) {
            if (!sm.conforms(endpoint.dynamicClassKey(), endpointClassKey)) continue;
            for (List<String> key : keys) {
                Result<Boolean> result = bound(groups.getOrDefault(
                                new Group(endpoint.stableId(), key), 0),
                        lower, upper, association.name(), endName + "/qualifier");
                if (result.isFailure()) return result;
            }
        }
        return Result.success(Boolean.TRUE);
    }

    private static List<List<String>> qualifierKeys(List<UmlQualifier> declarations) {
        List<List<String>> keys = new ArrayList<>();
        keys.add(List.of());
        for (UmlQualifier declaration : declarations) {
            List<List<String>> expanded = new ArrayList<>();
            for (List<String> prefix : keys) {
                for (OclValue value : declaration.finiteDomain()) {
                    List<String> key = new ArrayList<>(prefix);
                    key.add(GraphValueCodec.qualifierPayload(declaration.declaredType(), value));
                    expanded.add(List.copyOf(key));
                }
            }
            keys = expanded;
        }
        return List.copyOf(keys);
    }

    private static Result<Boolean> bound(int count, int lower, int upper,
                                         String association, String end) {
        if (count < lower || (upper != -1 && count > upper)) {
            return failure("VALIDREP_MULTIPLICITY",
                    association + " " + end + " multiplicity " + count
                            + " outside [" + lower + "," + (upper == -1 ? "*" : upper) + "]");
        }
        return Result.success(Boolean.TRUE);
    }

    private record Group(String objectId, List<String> qualifiers) {
        private Group {
            qualifiers = List.copyOf(qualifiers);
        }
    }

    private static <T> void increment(Map<T, Integer> counts, T key) {
        counts.merge(key, 1, Integer::sum);
    }

    private static UmlAssociation resolveAssociation(SchemaModel sm, String nameOrRole) {
        UmlAssociation a = sm.associationByName(nameOrRole);
        return a != null ? a : sm.associationByRole(nameOrRole);
    }

    private static List<String> qualifierPayloadsForEnd(UmlAssociation association,
                                                         Snapshot.LinkDef link,
                                                         boolean sourceEnd) {
        List<String> result = new ArrayList<>();
        List<UmlQualifier> declarations = sourceEnd
                ? association.sourceEndQualifiers() : association.targetEndQualifiers();
        List<org.uet.dse.ocl2cypher.source.model.QualifierValue> values =
                link.qualifierValuesForEnd(association, sourceEnd);
        for (int i = 0; i < values.size(); i++) {
            Object raw = values.get(i).value();
            if (!(raw instanceof OclValue value)) {
                throw new GraphValueCodec.CodecException("G_CODEC_CARRIER",
                        "qualifier value is not an OCL scalar");
            }
            result.add(GraphValueCodec.qualifierPayload(declarations.get(i).declaredType(), value));
        }
        return List.copyOf(result);
    }

    private static Result<Boolean> failure(String code, String message) {
        return Result.failure(Stage.F_G, code, message == null ? code : message);
    }
}
