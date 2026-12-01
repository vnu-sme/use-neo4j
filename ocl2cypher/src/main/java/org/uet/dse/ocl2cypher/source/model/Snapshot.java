package org.uet.dse.ocl2cypher.source.model;

import java.util.*;
import org.uet.dse.ocl2cypher.runtime.OclValue;

/**
 * The finite source snapshot {@code SN} at M0: typed objects, attribute
 * bindings, and typed binary links. All carriers are finite and every object
 * has exactly one dynamic class. The model is in-memory and immutable.
 *
 * <p>The snapshot is checked to {@code conform} to one concrete
 * {@link SchemaModel}: attribute and link validity, a single dynamic class per
 * object, acyclic inheritance, and qualifier arity/type. The graph
 * construction pass then builds one unified {@code G} whose snapshot
 * projection mirrors this instance.
 */
public final class Snapshot {

    public static final class ObjectDef {
        public final String stableId;
        public final String dynamicClassKey;

        public ObjectDef(String stableId, String dynamicClassKey) {
            this.stableId = Objects.requireNonNull(stableId, "stableId");
            this.dynamicClassKey = Objects.requireNonNull(dynamicClassKey, "dynamicClass");
        }

        public String stableId() {
            return stableId;
        }

        public String dynamicClassKey() {
            return dynamicClassKey;
        }
    }

    public static final class LinkDef {
        public final String associationName;
        public final String sourceStableId;
        public final String targetStableId;
        /** Legacy flat carrier retained for source fixtures and compatibility. */
        public final List<QualifierValue> qualifiers;
        public final List<QualifierValue> sourceEndQualifiers;
        public final List<QualifierValue> targetEndQualifiers;
        private final boolean endQualified;
        /** Source identity of the link object; null for an ordinary association link. */
        public final String associationClassObjectStableId;

        public LinkDef(String associationName, String sourceStableId, String targetStableId,
                       List<QualifierValue> qualifiers) {
            this(associationName, sourceStableId, targetStableId, qualifiers, null);
        }

        public LinkDef(String associationName, String sourceStableId, String targetStableId,
                       List<QualifierValue> qualifiers,
                       String associationClassObjectStableId) {
            this(associationName, sourceStableId, targetStableId, qualifiers,
                    List.of(), List.of(), false, associationClassObjectStableId);
        }

        public LinkDef(String associationName, String sourceStableId, String targetStableId,
                       List<QualifierValue> sourceEndQualifiers,
                       List<QualifierValue> targetEndQualifiers,
                       String associationClassObjectStableId) {
            this(associationName, sourceStableId, targetStableId,
                    joined(sourceEndQualifiers, targetEndQualifiers),
                    sourceEndQualifiers, targetEndQualifiers, true,
                    associationClassObjectStableId);
        }

        private LinkDef(String associationName, String sourceStableId, String targetStableId,
                        List<QualifierValue> qualifiers,
                        List<QualifierValue> sourceEndQualifiers,
                        List<QualifierValue> targetEndQualifiers,
                        boolean endQualified,
                        String associationClassObjectStableId) {
            this.associationName = Objects.requireNonNull(associationName, "assoc");
            this.sourceStableId = Objects.requireNonNull(sourceStableId, "source");
            this.targetStableId = Objects.requireNonNull(targetStableId, "target");
            this.qualifiers = List.copyOf(Objects.requireNonNull(qualifiers, "qualifiers"));
            this.sourceEndQualifiers = List.copyOf(Objects.requireNonNull(
                    sourceEndQualifiers, "source-end qualifiers"));
            this.targetEndQualifiers = List.copyOf(Objects.requireNonNull(
                    targetEndQualifiers, "target-end qualifiers"));
            this.endQualified = endQualified;
            this.associationClassObjectStableId = associationClassObjectStableId;
        }

        public LinkDef(String associationName, String sourceStableId, String targetStableId) {
            this(associationName, sourceStableId, targetStableId, List.of());
        }

        public List<QualifierValue> qualifierValuesForEnd(UmlAssociation association,
                                                           boolean sourceEnd) {
            if (endQualified) {
                return sourceEnd ? sourceEndQualifiers : targetEndQualifiers;
            }
            int sourceCount = association.sourceEndQualifiers().size();
            int targetCount = association.targetEndQualifiers().size();
            if (qualifiers.size() != sourceCount + targetCount) return List.of();
            return sourceEnd
                    ? List.copyOf(qualifiers.subList(0, sourceCount))
                    : List.copyOf(qualifiers.subList(sourceCount, qualifiers.size()));
        }

        private static List<QualifierValue> joined(List<QualifierValue> source,
                                                    List<QualifierValue> target) {
            ArrayList<QualifierValue> result = new ArrayList<>(
                    Objects.requireNonNull(source, "source-end qualifiers"));
            result.addAll(Objects.requireNonNull(target, "target-end qualifiers"));
            return List.copyOf(result);
        }
    }

    private final Map<String, ObjectDef> objects;
    private final Map<String, Map<String, OclValue>> attributeSlots;
    private final List<LinkDef> links;

    private Snapshot(Map<String, ObjectDef> objects,
                     Map<String, Map<String, OclValue>> attributeSlots,
                     List<LinkDef> links) {
        // Preserve source declaration order while exposing immutable views;
        // this keeps generated graph artifacts reproducible across runs.
        this.objects = Collections.unmodifiableMap(new LinkedHashMap<>(objects));
        Map<String, Map<String, OclValue>> slotsCopy = new LinkedHashMap<>();
        objects.keySet().forEach(k -> slotsCopy.put(k,
                Collections.unmodifiableMap(new LinkedHashMap<>(
                        attributeSlots.getOrDefault(k, Map.of())))));
        this.attributeSlots = Collections.unmodifiableMap(slotsCopy);
        this.links = List.copyOf(links);
    }

    public static Builder builder() {
        return new Builder();
    }

    public Collection<ObjectDef> objects() {
        return objects.values();
    }

    /** {@code |Inst_SN(C)|}: identity via {@code stableId} where {@code dyn(o) ⊑* C}. */
    public boolean hasObject(String stableId) {
        return objects.containsKey(stableId);
    }

    public ObjectDef object(String stableId) {
        return Objects.requireNonNull(objects.get(stableId), "no such object " + stableId);
    }

    /**
     * Missing scalar slot denotes no stored property; the interpreter then
     * answers the declared typed bottom, not an empty string or native null.
     */
    public Optional<OclValue> attributeSlot(String stableId, String attrName) {
        return Optional.ofNullable(
                attributeSlots.getOrDefault(stableId, Map.of()).get(attrName));
    }

    /** Immutable slot view used by source well-formedness and ValidRep checks. */
    public Map<String, OclValue> attributeSlots(String stableId) {
        return attributeSlots.getOrDefault(stableId, Map.of());
    }

    public List<LinkDef> links() {
        return links;
    }

    public static final class Builder {
        private final Map<String, ObjectDef> objects = new LinkedHashMap<>();
        private final Map<String, Map<String, OclValue>> slots = new LinkedHashMap<>();
        private final List<LinkDef> links = new ArrayList<>();
        private final Set<String> associationClassObjects = new HashSet<>();

        public Builder object(String stableId, String dynamicClass) {
            if (objects.containsKey(stableId)) {
                throw new IllegalArgumentException("duplicate object identity: " + stableId);
            }
            objects.put(stableId, new ObjectDef(stableId, dynamicClass));
            slots.computeIfAbsent(stableId, k -> new LinkedHashMap<>());
            return this;
        }

        public Builder attribute(String stableId, String attrName, OclValue value) {
            if (!objects.containsKey(stableId)) {
                throw new IllegalArgumentException("attribute owner is not an object: " + stableId);
            }
            Map<String, OclValue> objectSlots = slots.computeIfAbsent(
                    stableId, k -> new LinkedHashMap<>());
            if (objectSlots.containsKey(attrName)) {
                throw new IllegalArgumentException("duplicate attribute slot: "
                        + stableId + "." + attrName);
            }
            objectSlots.put(attrName, Objects.requireNonNull(value, "attribute value"));
            return this;
        }

        public Builder link(String associationName, String sourceStableId, String targetStableId) {
            if (!objects.containsKey(sourceStableId) || !objects.containsKey(targetStableId)) {
                throw new IllegalArgumentException("link endpoint is not an object: "
                        + sourceStableId + " -> " + targetStableId);
            }
            links.add(new LinkDef(associationName, sourceStableId, targetStableId));
            return this;
        }

        public Builder link(String associationName, String sourceStableId, String targetStableId,
                            List<QualifierValue> qualifiers) {
            if (!objects.containsKey(sourceStableId) || !objects.containsKey(targetStableId)) {
                throw new IllegalArgumentException("link endpoint is not an object: "
                        + sourceStableId + " -> " + targetStableId);
            }
            links.add(new LinkDef(associationName, sourceStableId, targetStableId, qualifiers));
            return this;
        }

        public Builder linkByEnds(String associationName, String sourceStableId,
                                  String targetStableId,
                                  List<QualifierValue> sourceEndQualifiers,
                                  List<QualifierValue> targetEndQualifiers) {
            if (!objects.containsKey(sourceStableId) || !objects.containsKey(targetStableId)) {
                throw new IllegalArgumentException("link endpoint is not an object: "
                        + sourceStableId + " -> " + targetStableId);
            }
            links.add(new LinkDef(associationName, sourceStableId, targetStableId,
                    sourceEndQualifiers, targetEndQualifiers, null));
            return this;
        }

        /** Bind one association-class object identity to exactly one link occurrence. */
        public Builder associationClassLink(String objectStableId, String associationName,
                                            String sourceStableId, String targetStableId) {
            return associationClassLink(objectStableId, associationName, sourceStableId,
                    targetStableId, List.of());
        }

        public Builder associationClassLink(String objectStableId, String associationName,
                                            String sourceStableId, String targetStableId,
                                            List<QualifierValue> qualifiers) {
            requireAssociationClassLink(objectStableId, sourceStableId, targetStableId);
            links.add(new LinkDef(associationName, sourceStableId, targetStableId,
                    qualifiers, objectStableId));
            return this;
        }

        public Builder associationClassLinkByEnds(String objectStableId,
                                                   String associationName,
                                                   String sourceStableId,
                                                   String targetStableId,
                                                   List<QualifierValue> sourceEndQualifiers,
                                                   List<QualifierValue> targetEndQualifiers) {
            requireAssociationClassLink(objectStableId, sourceStableId, targetStableId);
            links.add(new LinkDef(associationName, sourceStableId, targetStableId,
                    sourceEndQualifiers, targetEndQualifiers, objectStableId));
            return this;
        }

        /** Both participants and the occurrence are objects; one link per occurrence. */
        private void requireAssociationClassLink(String objectStableId, String sourceStableId,
                                                 String targetStableId) {
            if (!objects.containsKey(objectStableId)) {
                throw new IllegalArgumentException("association-class occurrence is not an object: "
                        + objectStableId);
            }
            if (!objects.containsKey(sourceStableId) || !objects.containsKey(targetStableId)) {
                throw new IllegalArgumentException("association-class participant is not an object: "
                        + sourceStableId + " -> " + targetStableId);
            }
            if (!associationClassObjects.add(objectStableId)) {
                throw new IllegalArgumentException("association-class object has multiple links: "
                        + objectStableId);
            }
        }

        public Snapshot build() {
            return new Snapshot(objects, slots, links);
        }
    }
}
