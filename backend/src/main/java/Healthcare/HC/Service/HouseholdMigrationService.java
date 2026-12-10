package Healthcare.HC.Service;

import Healthcare.HC.Entity.User;
import Healthcare.HC.Repository.UserRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;

/**
 * One-time, idempotent startup migration ensuring every existing non-staff user
 * gets a default household ("<name>'s family") as FAMILY_ADMIN and all their
 * existing records have their household reference populated. Staff accounts are never given households.
 */
@Service
public class HouseholdMigrationService {

    private static final Logger logger = LoggerFactory.getLogger(HouseholdMigrationService.class);

    private final UserRepository userRepository;
    private final HouseholdProvisioningService householdProvisioningService;

    public HouseholdMigrationService(UserRepository userRepository,
                                     HouseholdProvisioningService householdProvisioningService) {
        this.userRepository = userRepository;
        this.householdProvisioningService = householdProvisioningService;
    }

    @Transactional
    public void migrateExistingUsers() {
        List<User> allUsers = userRepository.findAll();
        int ensuredCount = 0;
        for (User user : allUsers) {
            if (HouseholdProvisioningService.isStaffUser(user)) {
                continue;
            }
            if (householdProvisioningService.ensureDefaultHouseholdAndBackfill(user) != null) {
                ensuredCount++;
            }
        }
        if (ensuredCount > 0) {
            logger.info("Idempotent household migration checked/ensured {} family user account(s).", ensuredCount);
        }
    }
}
