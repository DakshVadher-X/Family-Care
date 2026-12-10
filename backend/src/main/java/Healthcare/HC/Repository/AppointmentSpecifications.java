package Healthcare.HC.Repository;

import Healthcare.HC.Entity.Appointment;
import jakarta.persistence.criteria.JoinType;
import jakarta.persistence.criteria.Predicate;
import org.springframework.data.jpa.domain.Specification;

import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.Collection;
import java.util.List;

public final class AppointmentSpecifications {

    private AppointmentSpecifications() {
    }

    public static Specification<Appointment> withFilters(Long householdId,
                                                         boolean restrictToMemberIds,
                                                         Collection<Long> allowedMemberIds,
                                                         Long memberId,
                                                         String tab,
                                                         LocalDateTime now) {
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

            addTabPredicates(tab, now, root, cb, predicates);
            return cb.and(predicates.toArray(Predicate[]::new));
        };
    }

    public static Specification<Appointment> withFilters(Long userId, Long memberId, String tab, LocalDateTime now) {
        return (root, query, cb) -> {
            if (query != null && Long.class != query.getResultType() && long.class != query.getResultType()) {
                root.fetch("familyMember", JoinType.LEFT);
            }

            List<Predicate> predicates = new ArrayList<>();
            predicates.add(cb.equal(root.get("user").get("id"), userId));

            if (memberId != null) {
                predicates.add(cb.equal(root.get("familyMember").get("id"), memberId));
            }

            addTabPredicates(tab, now, root, cb, predicates);
            return cb.and(predicates.toArray(Predicate[]::new));
        };
    }

    private static void addTabPredicates(String tab,
                                         LocalDateTime now,
                                         jakarta.persistence.criteria.Root<Appointment> root,
                                         jakarta.persistence.criteria.CriteriaBuilder cb,
                                         List<Predicate> predicates) {
        if ("cancelled".equalsIgnoreCase(tab)) {
            predicates.add(cb.equal(root.get("status"), "CANCELLED"));
        } else if ("past".equalsIgnoreCase(tab)) {
            predicates.add(cb.or(
                    cb.equal(root.get("status"), "COMPLETED"),
                    cb.and(
                            cb.equal(root.get("status"), "SCHEDULED"),
                            cb.lessThan(root.get("dateTime"), now)
                    )
            ));
        } else {
            predicates.add(cb.equal(root.get("status"), "SCHEDULED"));
            predicates.add(cb.greaterThanOrEqualTo(root.get("dateTime"), now));
        }
    }
}
