package Healthcare.HC.Repository;

import Healthcare.HC.Entity.VitalReading;
import jakarta.persistence.criteria.JoinType;
import jakarta.persistence.criteria.Predicate;
import org.springframework.data.jpa.domain.Specification;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.Collection;
import java.util.List;

public final class VitalReadingSpecifications {

    private VitalReadingSpecifications() {
    }

    public static Specification<VitalReading> withFilters(Long householdId,
                                                          boolean restrictToMemberIds,
                                                          Collection<Long> allowedMemberIds,
                                                          Long memberId,
                                                          String type,
                                                          LocalDate startDate,
                                                          LocalDate endDate) {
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
            if (memberId != null) {
                predicates.add(cb.equal(root.get("familyMember").get("id"), memberId));
            }
            if (type != null && !type.isBlank() && !"ALL".equalsIgnoreCase(type.trim())) {
                predicates.add(cb.equal(root.get("type"), type.trim().toUpperCase()));
            }
            if (startDate != null) {
                predicates.add(cb.greaterThanOrEqualTo(root.get("recordedAt"), startDate.atStartOfDay()));
            }
            if (endDate != null) {
                predicates.add(cb.lessThan(root.get("recordedAt"), endDate.plusDays(1).atStartOfDay()));
            }

            return cb.and(predicates.toArray(Predicate[]::new));
        };
    }

    public static Specification<VitalReading> withFilters(Long userId,
                                                          Long memberId,
                                                          String type,
                                                          LocalDate startDate,
                                                          LocalDate endDate) {
        return (root, query, cb) -> {
            if (query != null && Long.class != query.getResultType() && long.class != query.getResultType()) {
                root.fetch("familyMember", JoinType.LEFT);
            }

            List<Predicate> predicates = new ArrayList<>();
            predicates.add(cb.equal(root.get("user").get("id"), userId));

            if (memberId != null) {
                predicates.add(cb.equal(root.get("familyMember").get("id"), memberId));
            }
            if (type != null && !type.isBlank() && !"ALL".equalsIgnoreCase(type.trim())) {
                predicates.add(cb.equal(root.get("type"), type.trim().toUpperCase()));
            }
            if (startDate != null) {
                predicates.add(cb.greaterThanOrEqualTo(root.get("recordedAt"), startDate.atStartOfDay()));
            }
            if (endDate != null) {
                predicates.add(cb.lessThan(root.get("recordedAt"), endDate.plusDays(1).atStartOfDay()));
            }

            return cb.and(predicates.toArray(Predicate[]::new));
        };
    }
}
