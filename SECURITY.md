# Security Policy

## Supported Scope
TaskOps is an educational and engineering portfolio reference platform using local Docker Compose and Nginx.

## Security Practices Implemented
- Salted PBKDF2-HMAC-SHA256 password hashing (120,000 iterations)
- HMAC-SHA256 signed JWT tokens with expiration checks
- SQLAlchemy ORM parameterized database queries
- Non-root backend container execution (`appuser`)
- `no-new-privileges:true` and least-privilege `cap_drop: [ALL]` container policies
- Strict `.env` exclusion from Git and container image contexts

## Reporting a Vulnerability
If you discover a security bug or unsafe configuration, please do **not** open a public issue containing exploit details or secrets. Reach out privately via GitHub (`@RAMKISHORMB`) or email listed on the author profile with steps to reproduce cleanly.
