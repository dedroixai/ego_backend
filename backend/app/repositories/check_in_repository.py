"""Data access for CHECK_IN.

Source: app/models/check_in.py.
"""

import uuid

from sqlalchemy import select

from app.models.check_in import CheckIn
from app.repositories.base import BaseRepository


class CheckInRepository(BaseRepository[CheckIn]):
    model = CheckIn

    async def get_by_match(self, match_id: uuid.UUID) -> CheckIn | None:
        result = await self.session.execute(select(CheckIn).where(CheckIn.match_id == match_id))
        return result.scalar_one_or_none()
