package Healthcare.HC.Repository;

import Healthcare.HC.Entity.PortalSetting;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

@Repository
public interface PortalSettingRepository extends JpaRepository<PortalSetting, String> {
}
