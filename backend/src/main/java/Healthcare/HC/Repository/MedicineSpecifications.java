package Healthcare.HC.Repository;

import Healthcare.HC.Entity.Medicine;
import jakarta.persistence.criteria.JoinType;
import jakarta.persistence.criteria.Predicate;
import org.springframework.data.jpa.domain.Specification;

import java.util.ArrayList;
import java.util.Collection;
import java.util.List;

/**
 * Dynamic JPA Criteria Specifications for filtering household-scoped {@link Medicine} rows
 * without PostgreSQL untyped-null parameter patterns.
 */
public final class MedicineSpecifications {

    private MedicineSpecifications() {
    }

    public static Specification<Medicine> withFilters(Long householdId,
                                                      boolean restrictToMemberIds,
                                                      Collection<Long> allowedMemberIds,
                                                      Long familyMemberId,
                                                      Boolean active) {
        return (root, query, cb) -> {
            if (query != null && Long.class != query.getResultType() && long.class != query.getResultType()) {
                root.fetch("familyMember", JoinType.LEFT);
            }

            List<Predicate> predicates = new ArrayList<>();
            predicates.add(cb.equal(root.get("household").get("id"), householdId));

            if (restrictToMemberIds) {
                if (allowedMemberIds == null || allowedMemberIds.isEmpty()) {
                    predicates.add(cb.disjunction());
                } else {
                    predicates.add(root.get("familyMember").get("id").in(allowedMemberIds));
                }
            }
            if (familyMemberId != null) {
                predicates.add(cb.equal(root.get("familyMember").get("id"), familyMemberId));
            }
            if (active != null) {
                predicates.add(cb.equal(root.get("active"), active));
            }

            return cb.and(predicates.toArray(Predicate[]::new));
        };
    }

    public static Specification<Medicine> withFilters(Long userId, Long familyMemberId, Boolean active) {
        return (root, query, cb) -> {
            if (query != null && Long.class != query.getResultType() && long.class != query.getResultType()) {
                root.fetch("familyMember", JoinType.LEFT);
            }

            List<Predicate> predicates = new ArrayList<>();
            predicates.add(cb.equal(root.get("user").get("id"), userId));

            if (familyMemberId != null) {
                predicates.add(cb.equal(root.get("familyMember").get("id"), familyMemberId));
            }
            if (active != null) {
                predicates.add(cb.equal(root.get("active"), active));
            }

            return cb.and(predicates.toArray(Predicate[]::new));
        };
    }
}
