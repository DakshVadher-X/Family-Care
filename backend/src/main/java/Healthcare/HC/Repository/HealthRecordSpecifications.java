package Healthcare.HC.Repository;

import Healthcare.HC.Entity.HealthRecord;
import jakarta.persistence.criteria.JoinType;
import jakarta.persistence.criteria.Predicate;
import org.springframework.data.jpa.domain.Specification;

import java.util.ArrayList;
import java.util.Collection;
import java.util.List;
import java.util.Locale;

public final class HealthRecordSpecifications {

    private static final char LIKE_ESCAPE_CHAR = '!';

    private HealthRecordSpecifications() {
    }

    public static Specification<HealthRecord> withFilters(Long householdId,
                                                          boolean restrictToMemberIds,
                                                          Collection<Long> allowedMemberIds,
                                                          Long memberId,
                                                          String type,
                                                          String titleQuery) {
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
                predicates.add(cb.equal(root.get("type"), type.trim().toUpperCase(Locale.ROOT)));
            }
            if (titleQuery != null && !titleQuery.isBlank()) {
                String pattern = "%" + escapeLike(titleQuery.trim().toLowerCase(Locale.ROOT)) + "%";
                predicates.add(cb.like(cb.lower(root.get("title")), pattern, LIKE_ESCAPE_CHAR));
            }

            return cb.and(predicates.toArray(Predicate[]::new));
        };
    }

    public static Specification<HealthRecord> withFilters(Long userId, Long memberId, String type, String titleQuery) {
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
                predicates.add(cb.equal(root.get("type"), type.trim().toUpperCase(Locale.ROOT)));
            }
            if (titleQuery != null && !titleQuery.isBlank()) {
                String pattern = "%" + escapeLike(titleQuery.trim().toLowerCase(Locale.ROOT)) + "%";
                predicates.add(cb.like(cb.lower(root.get("title")), pattern, LIKE_ESCAPE_CHAR));
            }

            return cb.and(predicates.toArray(Predicate[]::new));
        };
    }

    private static String escapeLike(String value) {
        return value
                .replace("!", "!!")
                .replace("%", "!%")
                .replace("_", "!_");
    }
}
