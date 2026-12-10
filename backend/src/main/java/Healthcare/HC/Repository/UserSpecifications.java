package Healthcare.HC.Repository;

import Healthcare.HC.Entity.User;
import jakarta.persistence.criteria.Predicate;
import org.springframework.data.jpa.domain.Specification;

import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

/**
 * Dynamic JPA Criteria Specifications for searching {@link User} accounts
 * with escaped LIKE wildcards and no untyped-null parameter issues on PostgreSQL.
 */
public final class UserSpecifications {

    private static final char LIKE_ESCAPE_CHAR = '!';

    private UserSpecifications() {
    }

    public static Specification<User> withFilters(String query, String status) {
        return (root, criteriaQuery, cb) -> {
            List<Predicate> predicates = new ArrayList<>();

            if (status != null && !status.isBlank() && !"ALL".equalsIgnoreCase(status.trim())) {
                predicates.add(cb.equal(root.get("status"), status.trim()));
            }

            if (query != null && !query.isBlank()) {
                String pattern = "%" + escapeLike(query.trim().toLowerCase(Locale.ROOT)) + "%";
                predicates.add(cb.or(
                        cb.like(cb.lower(root.get("fullName")), pattern, LIKE_ESCAPE_CHAR),
                        cb.like(cb.lower(root.get("email")), pattern, LIKE_ESCAPE_CHAR)
                ));
            }

            return predicates.isEmpty() ? null : cb.and(predicates.toArray(Predicate[]::new));
        };
    }

    static String escapeLike(String value) {
        return value
                .replace("!", "!!")
                .replace("%", "!%")
                .replace("_", "!_");
    }
}
