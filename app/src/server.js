const express = require("express");
const {
  SecretsManagerClient,
  GetSecretValueCommand,
} = require("@aws-sdk/client-secrets-manager");

const app = express();
const PORT = process.env.PORT || 3000;
const SECRET_NAME = process.env.SECRET_NAME || "dev/secure-microservice/app";
const AWS_REGION = process.env.AWS_REGION || "us-east-1";

// ── In-memory cache for the greeting secret ──────────────────────────
let cachedGreeting = null;

async function getGreeting() {
  if (cachedGreeting) return cachedGreeting;

  const client = new SecretsManagerClient({ region: AWS_REGION });
  const response = await client.send(
    new GetSecretValueCommand({ SecretId: SECRET_NAME })
  );
  const parsed = JSON.parse(response.SecretString);
  cachedGreeting = parsed.GREETING || "Hello from ECS Fargate!";
  return cachedGreeting;
}

// ── Routes ───────────────────────────────────────────────────────────
app.get("/health", (_req, res) => {
  res.status(200).json({ status: "healthy" });
});

app.get("/", async (_req, res) => {
  try {
    const greeting = await getGreeting();
    res.json({ message: greeting, service: "secure-microservice" });
  } catch (err) {
    console.error("Error fetching secret:", err.message);
    res
      .status(500)
      .json({ error: "Could not retrieve greeting", detail: err.message });
  }
});

// ── Start server (only when run directly, not during tests) ──────────
if (require.main === module) {
  app.listen(PORT, () => {
    console.log(`Server listening on port ${PORT}`);
  });
}

module.exports = app;
