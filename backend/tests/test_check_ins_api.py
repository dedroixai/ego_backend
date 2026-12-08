"""Integration tests for the Check-In API
(POST /api/v1/applications/{id}/check-in/regenerate,
POST /api/v1/applications/{id}/check-in/verify,
GET /api/v1/applications/{id}/check-in).

Mirrors the strategy established in tests/test_applications_api.py.
Skipped automatically if TEST_DATABASE_URL isn't configured; never touches
Supabase DATABASE_URL. No Razorpay involved at all - check-in has no
dependency on the payment integration beyond a match already being in
`payment_held` status.
"""

import uuid
from datetime import datetime, timedelta, timezone
from decimal import Decimal

from httpx import ASGITransport, AsyncClient
from sqlalchemy.ext.asyncio import AsyncSession

from app.auth.dependencies import get_current_user
from app.db.dependencies import get_db
from app.main import app
from app.models.job import Job
from app.models.job_match import JobMatch
from app.models.user import User
from app.repositories.business_repository import HiringPartyRepository
from app.repositories.check_in_repository import CheckInRepository
from app.repositories.completion_verification_repository import CompletionVerificationRepository
from app.repositories.job_category_repository import JobCategoryRepository
from app.repositories.job_match_repository import JobMatchRepository
from app.repositories.job_repository import JobRepository
from app.repositories.user_repository import UserRepository
from app.repositories.worker_repository import WorkerRepository


def _phone() -> str:
    return f"+91{uuid.uuid4().int % 10**10:010d}"


async def _seed_user(db_session: AsyncSession, **overrides: object) -> User:
    defaults = {"phone": _phone(), "language": "en", "role": "worker"}
    defaults.update(overrides)
    user = await UserRepository(db_session).create(**defaults)
    await db_session.commit()
    return user


async def _seed_business(db_session: AsyncSession) -> User:
    user = await _seed_user(db_session, role="hiring_party")
    await HiringPartyRepository(db_session).create(user_id=user.user_id, account_type="business")
    await db_session.commit()
    return user


async def _seed_worker(db_session: AsyncSession) -> User:
    user = await _seed_user(db_session, role="worker")
    await WorkerRepository(db_session).create(user_id=user.user_id, name="Jane", skills=[], service_locations=[])
    await db_session.commit()
    return user


async def _seed_category(db_session: AsyncSession) -> uuid.UUID:
    category = await JobCategoryRepository(db_session).create(name=f"Category {uuid.uuid4()}")
    await db_session.commit()
    return category.category_id


async def _seed_job(db_session: AsyncSession, hiring_party_id: uuid.UUID, category_id: uuid.UUID) -> Job:
    job = await JobRepository(db_session).create(
        hiring_party_id=hiring_party_id,
        category_id=category_id,
        title="Fix leaking pipe",
        description="desc",
        budget=Decimal("1500.00"),
        location="Mumbai",
        status="open",
    )
    await db_session.commit()
    return job


async def _seed_match(
    db_session: AsyncSession, job_id: uuid.UUID, worker_id: uuid.UUID, *, status: str = "payment_held"
) -> JobMatch:
    match = await JobMatchRepository(db_session).create(job_id=job_id, worker_id=worker_id, status=status)
    await db_session.commit()
    return match


async def _seed_check_in(
    db_session: AsyncSession,
    match_id: uuid.UUID,
    *,
    pin_code: str = "123456",
    status: str = "pending",
    attempts: int = 0,
    expires_at: datetime | None = None,
):
    check_in = await CheckInRepository(db_session).create(
        match_id=match_id,
        pin_code=pin_code,
        expires_at=expires_at or (datetime.now(timezone.utc) + timedelta(minutes=10)),
        attempts=attempts,
        status=status,
    )
    await db_session.commit()
    return check_in


def _authenticate_as(user: User, db_session: AsyncSession) -> None:
    async def override_get_current_user() -> User:
        return user

    async def override_get_db() -> AsyncSession:
        return db_session

    app.dependency_overrides[get_current_user] = override_get_current_user
    app.dependency_overrides[get_db] = override_get_db


async def _client() -> AsyncClient:
    return AsyncClient(transport=ASGITransport(app=app), base_url="http://testserver")


async def _teardown() -> None:
    app.dependency_overrides.clear()


# =====================================================================
# Regenerate (business)
# =====================================================================


async def test_worker_cannot_regenerate_pin(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)
    await _seed_check_in(db_session, match.match_id)
    _authenticate_as(worker, db_session)
    try:
        async with await _client() as client:
            response = await client.post(f"/api/v1/applications/{match.match_id}/check-in/regenerate")
    finally:
        await _teardown()
    assert response.status_code == 403


async def test_other_business_cannot_regenerate_pin(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    other_business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)
    await _seed_check_in(db_session, match.match_id)
    _authenticate_as(other_business, db_session)
    try:
        async with await _client() as client:
            response = await client.post(f"/api/v1/applications/{match.match_id}/check-in/regenerate")
    finally:
        await _teardown()
    assert response.status_code == 403


async def test_business_can_regenerate_pin(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)
    original = await _seed_check_in(db_session, match.match_id, pin_code="000000")
    original_pin_code = original.pin_code  # snapshot now - `original` is the
    # same in-memory ORM instance the service will mutate in place below
    # (same session, same PK -> SQLAlchemy's identity map), so reading
    # `original.pin_code` AFTER the request would reflect the new value.
    _authenticate_as(business, db_session)
    try:
        async with await _client() as client:
            response = await client.post(f"/api/v1/applications/{match.match_id}/check-in/regenerate")
    finally:
        await _teardown()
    assert response.status_code == 200
    body = response.json()
    assert len(body["pin_code"]) == 6
    assert body["pin_code"] != original_pin_code
    assert body["status"] == "pending"
    assert body["attempts"] == 0


async def test_cannot_regenerate_after_already_verified(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)
    await _seed_check_in(db_session, match.match_id, status="verified")
    _authenticate_as(business, db_session)
    try:
        async with await _client() as client:
            response = await client.post(f"/api/v1/applications/{match.match_id}/check-in/regenerate")
    finally:
        await _teardown()
    assert response.status_code == 409


# =====================================================================
# Verify (worker)
# =====================================================================


async def test_business_cannot_verify_pin(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)
    await _seed_check_in(db_session, match.match_id, pin_code="123456")
    _authenticate_as(business, db_session)
    try:
        async with await _client() as client:
            response = await client.post(
                f"/api/v1/applications/{match.match_id}/check-in/verify", json={"pin_code": "123456"}
            )
    finally:
        await _teardown()
    assert response.status_code == 403


async def test_other_worker_cannot_verify_pin(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    other_worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)
    await _seed_check_in(db_session, match.match_id, pin_code="123456")
    _authenticate_as(other_worker, db_session)
    try:
        async with await _client() as client:
            response = await client.post(
                f"/api/v1/applications/{match.match_id}/check-in/verify", json={"pin_code": "123456"}
            )
    finally:
        await _teardown()
    assert response.status_code == 403


async def test_worker_can_verify_correct_pin(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)
    await _seed_check_in(db_session, match.match_id, pin_code="123456")
    _authenticate_as(worker, db_session)
    try:
        async with await _client() as client:
            response = await client.post(
                f"/api/v1/applications/{match.match_id}/check-in/verify", json={"pin_code": "123456"}
            )
    finally:
        await _teardown()
    assert response.status_code == 200
    body = response.json()
    assert body["status"] == "verified"
    assert body["verified_at"] is not None
    assert "pin_code" not in body

    persisted_match = await JobMatchRepository(db_session).get_by_id(match.match_id)
    assert persisted_match is not None
    assert persisted_match.status == "in_progress"

    verification = await CompletionVerificationRepository(db_session).get_by_match(match.match_id)
    assert verification is not None
    assert verification.worker_confirmed is False
    assert verification.hiring_party_confirmed is False


async def test_verify_is_idempotent_once_already_verified(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id, status="in_progress")
    await _seed_check_in(db_session, match.match_id, pin_code="123456", status="verified")
    _authenticate_as(worker, db_session)
    try:
        async with await _client() as client:
            response = await client.post(
                f"/api/v1/applications/{match.match_id}/check-in/verify", json={"pin_code": "wrong"}
            )
    finally:
        await _teardown()
    # Already verified - a stale client retry (even with a wrong/garbled
    # pin) must not fail; it's a no-op, not a fresh attempt.
    assert response.status_code == 200
    assert response.json()["status"] == "verified"


async def test_wrong_pin_increments_attempts(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)
    await _seed_check_in(db_session, match.match_id, pin_code="123456")
    _authenticate_as(worker, db_session)
    try:
        async with await _client() as client:
            response = await client.post(
                f"/api/v1/applications/{match.match_id}/check-in/verify", json={"pin_code": "000000"}
            )
    finally:
        await _teardown()
    assert response.status_code == 422

    check_in = await CheckInRepository(db_session).get_by_match(match.match_id)
    assert check_in is not None
    assert check_in.attempts == 1
    assert check_in.status == "pending"


async def test_pin_locks_after_max_attempts(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)
    await _seed_check_in(db_session, match.match_id, pin_code="123456", attempts=4)
    _authenticate_as(worker, db_session)
    try:
        async with await _client() as client:
            first = await client.post(
                f"/api/v1/applications/{match.match_id}/check-in/verify", json={"pin_code": "000000"}
            )
            second = await client.post(
                f"/api/v1/applications/{match.match_id}/check-in/verify", json={"pin_code": "123456"}
            )
    finally:
        await _teardown()
    assert first.status_code == 422
    assert second.status_code == 422  # locked now - even the correct PIN is rejected

    check_in = await CheckInRepository(db_session).get_by_match(match.match_id)
    assert check_in is not None
    assert check_in.status == "locked"
    assert check_in.attempts == 5


async def test_expired_pin_rejected(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)
    await _seed_check_in(
        db_session,
        match.match_id,
        pin_code="123456",
        expires_at=datetime.now(timezone.utc) - timedelta(minutes=1),
    )
    _authenticate_as(worker, db_session)
    try:
        async with await _client() as client:
            response = await client.post(
                f"/api/v1/applications/{match.match_id}/check-in/verify", json={"pin_code": "123456"}
            )
    finally:
        await _teardown()
    assert response.status_code == 409

    check_in = await CheckInRepository(db_session).get_by_match(match.match_id)
    assert check_in is not None
    assert check_in.status == "expired"


# =====================================================================
# View (either party, PIN visibility differs by role)
# =====================================================================


async def test_business_viewer_sees_pin(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)
    await _seed_check_in(db_session, match.match_id, pin_code="654321")
    _authenticate_as(business, db_session)
    try:
        async with await _client() as client:
            response = await client.get(f"/api/v1/applications/{match.match_id}/check-in")
    finally:
        await _teardown()
    assert response.status_code == 200
    assert response.json()["pin_code"] == "654321"


async def test_worker_viewer_does_not_see_pin(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)
    await _seed_check_in(db_session, match.match_id, pin_code="654321")
    _authenticate_as(worker, db_session)
    try:
        async with await _client() as client:
            response = await client.get(f"/api/v1/applications/{match.match_id}/check-in")
    finally:
        await _teardown()
    assert response.status_code == 200
    assert "pin_code" not in response.json()


async def test_unrelated_user_cannot_view_check_in(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    other_worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)
    await _seed_check_in(db_session, match.match_id)
    _authenticate_as(other_worker, db_session)
    try:
        async with await _client() as client:
            response = await client.get(f"/api/v1/applications/{match.match_id}/check-in")
    finally:
        await _teardown()
    assert response.status_code == 403
