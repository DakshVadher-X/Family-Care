package Healthcare.HC.Config;

import Healthcare.HC.Service.HouseholdMigrationService;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.core.annotation.Order;
import org.springframework.stereotype.Component;

/**
 * Runs the idempotent household migration once at startup after AdminBootstrap.
 */
@Component
@Order(20)
public class HouseholdMigrationBootstrap implements ApplicationRunner {

    private final HouseholdMigrationService householdMigrationService;

    public HouseholdMigrationBootstrap(HouseholdMigrationService householdMigrationService) {
        this.householdMigrationService = householdMigrationService;
    }

    @Override
    public void run(ApplicationArguments args) {
        householdMigrationService.migrateExistingUsers();
    }
}
