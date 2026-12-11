from datetime import datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field


class UserAuthIn(BaseModel):
    email: str = Field(min_length=5, max_length=255)
    password: str = Field(min_length=8, max_length=128)


class TokenOut(BaseModel):
    access_token: str
    token_type: str = "bearer"


class TaskCreate(BaseModel):
    title: str = Field(min_length=2, max_length=160)
    priority: Literal["low", "medium", "high"] = "medium"


class TaskUpdate(BaseModel):
    title: str | None = Field(default=None, min_length=2, max_length=160)
    priority: Literal["low", "medium", "high"] | None = None
    done: bool | None = None


class TaskOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    title: str
    priority: str
    done: bool
    created_at: datetime


class HealthOut(BaseModel):
    status: str
    database: str | None = None
