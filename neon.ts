import { defineConfig } from "@neon/config/v1";

export default defineConfig({
  // Declare your Neon services here
  auth: false,
  functions: {
    api: {
      name: "FamilyCare API",
      source: "functions/api.ts",
      env: {
        HEALTHCARE_DATABASE_URL: {
          value: process.env.HEALTHCARE_DATABASE_URL,
          required: true,
        },
        JWT_SECRET: {
          value: process.env.JWT_SECRET,
          required: true,
        },
        SMTP_USER: {
          value: process.env.SMTP_USER,
          required: true,
        },
        SMTP_PASS: {
          value: process.env.SMTP_PASS,
          required: true,
        },
      },
    },
  },
  // Branch policy: per-branch tuning
  branch: (branch) => {
    if (branch.isDefault) {
      // Default branch: no overrides, uses project defaults
      return {};
    }
    if (!branch.exists) {
      // New non-default branches: auto-expire
      // Run `neon checkout <name>` to create a new branch with these settings
      return { ttl: "7d" };
    }
    // Existing branch: no changes
    return {};
  },
});
