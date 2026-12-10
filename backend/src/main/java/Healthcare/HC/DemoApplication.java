package Healthcare.HC;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;

import java.io.IOException;
import java.net.URI;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;

@SpringBootApplication
public class DemoApplication {

	public static void main(String[] args) {
		loadLocalEnvDefaults();
		SpringApplication.run(DemoApplication.class, args);
	}

	private static void loadLocalEnvDefaults() {
		for (Path candidate : List.of(Path.of(".env.local"), Path.of("../.env.local"), Path.of("demo/.env.local"))) {
			if (Files.isRegularFile(candidate)) {
				try {
					for (String rawLine : Files.readAllLines(candidate)) {
						String line = rawLine.trim();
						if (line.isEmpty() || line.startsWith("#")) {
							continue;
						}
						int eq = line.indexOf('=');
						if (eq <= 0) {
							continue;
						}
						String key = line.substring(0, eq).trim();
						String value = line.substring(eq + 1).trim();
						if (value.startsWith("\"") && value.endsWith("\"") && value.length() >= 2) {
							value = value.substring(1, value.length() - 1);
						}
						if (!key.isEmpty() && System.getenv(key) == null && System.getProperty(key) == null) {
							System.setProperty(key, value);
						}
					}
				} catch (IOException ignored) {
				}
				break;
			}
		}

		// Support Neon/Cloud DATABASE_URL automatically
		String databaseUrl = System.getProperty("DATABASE_URL", System.getenv("DATABASE_URL"));
		if (databaseUrl != null && !databaseUrl.isBlank() && System.getProperty("spring.datasource.url") == null) {
			try {
				String normalized = databaseUrl.replace("postgresql://", "http://").replace("postgres://", "http://");
				URI uri = new URI(normalized);
				String userInfo = uri.getUserInfo();
				if (userInfo != null && userInfo.contains(":")) {
					String[] parts = userInfo.split(":", 2);
					System.setProperty("spring.datasource.username", parts[0]);
					System.setProperty("spring.datasource.password", parts[1]);
				}
				int port = uri.getPort() > 0 ? uri.getPort() : 5432;
				String path = uri.getPath();
				String dbName = (path != null && path.length() > 1) ? path.substring(1) : "neondb";
				String query = uri.getQuery() != null ? "?" + uri.getQuery() : "?sslmode=require";
				if (!query.contains("sslmode=")) {
					query += (query.contains("?") ? "&" : "?") + "sslmode=require";
				}
				String jdbcUrl = "jdbc:postgresql://" + uri.getHost() + ":" + port + "/" + dbName + query;
				System.setProperty("spring.datasource.url", jdbcUrl);
			} catch (Exception e) {
				System.err.println("Failed to parse DATABASE_URL: " + e.getMessage());
			}
		}
	}
}           
