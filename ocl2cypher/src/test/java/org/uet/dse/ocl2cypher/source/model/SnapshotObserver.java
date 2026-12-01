package org.uet.dse.ocl2cypher.source.model;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import org.uet.dse.ocl2cypher.runtime.OclValue;

/**
 * Source-side observers over a {@link Snapshot}: class extents, link targets and
 * association-class occurrences. The Core/OMG oracles evaluate OCL directly on
 * the snapshot through these, independently of the graph encoding.
 */
public final class SnapshotObserver {
    private SnapshotObserver() {
    }

    public static List<String> objectsOfClass(Snapshot snapshot, SchemaModel sm, String classKey) {
        List<String> r = new ArrayList<>();
        for (Snapshot.ObjectDef o : snapshot.objects()) {
            if (sm.conforms(o.dynamicClassKey, classKey)) {
                r.add(o.stableId);
            }
        }
        return Collections.unmodifiableList(r);
    }

    public static List<String> linkTargets(Snapshot snapshot, SchemaModel sm, String role,
                                           String sourceStableId) {
        return linkTargets(snapshot, sm, role, sourceStableId, false, List.of());
    }

    public static List<String> linkTargets(Snapshot snapshot, SchemaModel sm, String role,
                                           String sourceStableId, boolean reverse,
                                           List<OclValue> qualifierValues) {
        var object = snapshot.object(sourceStableId);
        var navigation = sm.navigation(object.dynamicClassKey, role);
        if (navigation == null || navigation.reverse() != reverse) {
            throw new IllegalArgumentException("no association for role " + role);
        }
        var assoc = navigation.association();
        // An empty qualifier list is the low-level observer's wildcard read;
        // OCL admission enforces explicit arity for qualified navigation.
        List<UmlQualifier> qualifierDeclarations = assoc.qualifiersForNavigation(reverse);
        if (!qualifierValues.isEmpty()
                && qualifierValues.size() != qualifierDeclarations.size()) {
            return List.of();
        }
        List<String> r = new ArrayList<>();
        for (Snapshot.LinkDef l : snapshot.links()) {
            boolean endpoint = reverse
                    ? l.targetStableId.equals(sourceStableId)
                    : l.sourceStableId.equals(sourceStableId);
            UmlAssociation linkAssociation = sm.associationByName(l.associationName);
            if (linkAssociation == null) {
                linkAssociation = sm.associationByRole(l.associationName);
            }
            if (linkAssociation == null || !linkAssociation.key().equals(assoc.key()) || !endpoint) {
                continue;
            }
            if (!qualifierValues.isEmpty()) {
                List<QualifierValue> stored = l.qualifierValuesForEnd(assoc, reverse);
                boolean matches = stored.size() == qualifierValues.size();
                for (int i = 0; matches && i < qualifierValues.size(); i++) {
                    Object raw = stored.get(i).value();
                    OclValue expected = qualifierValues.get(i);
                    matches = raw instanceof OclValue ov
                            ? ov.equals(expected)
                            : String.valueOf(raw).equals(qualifierText(expected));
                }
                if (!matches) {
                    continue;
                }
            }
            r.add(reverse ? l.sourceStableId : l.targetStableId);
        }
        return Collections.unmodifiableList(r);
    }

    /** Source observer for participant-to-association-class-object navigation. */
    public static List<String> associationClassObjects(Snapshot snapshot, SchemaModel sm,
                                                       String associationClassName,
                                                       String participantStableId,
                                                       List<OclValue> qualifierValues) {
        var navigation = sm.associationClassNavigation(
                snapshot.object(participantStableId).dynamicClassKey, associationClassName);
        if (navigation == null) {
            throw new IllegalArgumentException("no association-class navigation "
                    + associationClassName);
        }
        List<UmlQualifier> qualifierDeclarations = navigation.association()
                .qualifiersForNavigation(navigation.receiverIsTarget());
        if (!qualifierValues.isEmpty()
                && qualifierValues.size() != qualifierDeclarations.size()) {
            return List.of();
        }
        List<String> result = new ArrayList<>();
        for (Snapshot.LinkDef link : snapshot.links()) {
            if (link.associationClassObjectStableId == null) continue;
            UmlAssociation association = sm.associationByName(link.associationName);
            if (association == null || !association.key().equals(
                    navigation.association().key())) continue;
            String participant = navigation.receiverIsTarget()
                    ? link.targetStableId : link.sourceStableId;
            if (!participantStableId.equals(participant)) continue;
            if (!qualifierValues.isEmpty()) {
                List<QualifierValue> stored = link.qualifierValuesForEnd(
                        association, navigation.receiverIsTarget());
                boolean matches = stored.size() == qualifierValues.size();
                for (int i = 0; matches && i < qualifierValues.size(); i++) {
                    Object raw = stored.get(i).value();
                    matches = raw instanceof OclValue value
                            && value.equals(qualifierValues.get(i));
                }
                if (!matches) continue;
            }
            result.add(link.associationClassObjectStableId);
        }
        return Collections.unmodifiableList(result);
    }

    private static String qualifierText(OclValue value) {
        if (value instanceof OclValue.IntegerValue i) return i.value().toString();
        if (value instanceof OclValue.RealValue r) return r.value().toPlainString();
        if (value instanceof OclValue.StringValue s) return s.value();
        if (value instanceof OclValue.BooleanValue b) return Boolean.toString(
                b.bool() == OclValue.BooleanValue.Bool3.TRUE);
        return String.valueOf(value);
    }
}
