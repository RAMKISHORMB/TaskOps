import logging
import os
from functools import lru_cache

_DEFAULT_WEAK_SECRET = "dev-insecure-secret-change-in-production"


class Settings:
    database_url: str
    jwt_secret: str
    jwt_ttl_seconds: int
    cors_origins: list[str]
    log_level: str

    def __init__(self) -> None:
        self.database_url = os.getenv("DATABASE_URL", "sqlite:///./taskops_dev.db")
        self.jwt_secret = os.getenv("JWT_SECRET", _DEFAULT_WEAK_SECRET)
        if self.jwt_secret == _DEFAULT_WEAK_SECRET or self.jwt_secret.startswith("change_me"):
            logging.getLogger("taskops").warning(
                "Using placeholder/fallback JWT_SECRET; set a strong secret in .env before production use."
            )
        self.jwt_ttl_seconds = int(os.getenv("JWT_TTL_SECONDS", "3600"))
        raw_origins = os.getenv("CORS_ORIGINS", "http://localhost:8088,http://localhost:8080,http://localhost:5173")
        self.cors_origins = [o.strip() for o in raw_origins.split(",") if o.strip()]
        self.log_level = os.getenv("LOG_LEVEL", "INFO")


@lru_cache
def get_settings() -> Settings:
    return Settings()
