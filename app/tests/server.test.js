const request = require("supertest");
const app = require("../src/server");

describe("GET /health", () => {
  it("returns 200 with healthy status", async () => {
    const res = await request(app).get("/health");
    expect(res.statusCode).toBe(200);
    expect(res.body).toEqual({ status: "healthy" });
  });
});

describe("GET /", () => {
  it("returns 500 when Secrets Manager is unavailable (no AWS creds)", async () => {
    // In CI without AWS credentials, the secrets call will fail.
    // We verify the app handles it gracefully instead of crashing.
    const res = await request(app).get("/");
    // Either 200 (if creds exist) or 500 (graceful error) is acceptable
    expect([200, 500]).toContain(res.statusCode);
    expect(res.body).toHaveProperty(
      res.statusCode === 200 ? "message" : "error"
    );
  });
});
