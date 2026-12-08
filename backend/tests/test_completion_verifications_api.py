"""Integration tests for the Completion API
(GET /api/v1/applications/{id}/completion,
POST /api/v1/applications/{id}/completion/confirm).

Mirrors the strategy established in tests/test_applications_api.py.
Skipped automatically if TEST_DATABASE_URL isn't configured; never touches
Supabase DATABASE_URL. No Razorpay network calls - `release_escrow` is
currently a ledger-only operation (see PaymentService's docstring), so
nothing here needs mocking.
"""

import uuid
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
from app.repositories.completion_verification_repository import CompletionVerificationRepository
from app.repositories.connection_repository import ConnectionRepository
from app.repositories.job_category_repository import JobCategoryRepository
from app.repositories.job_match_repository import JobMatchRepository
from app.repositories.job_repository import JobRepository
from app.repositories.payment_repository import PaymentRepository
from app.repositories.user_repository import UserRepository
from app.repositories.withdrawal_repository import WithdrawalRepository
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
    db_session: AsyncSession, job_id: uuid.UUID, worker_id: uuid.UUID, *, status: str = "in_progress"
) -> JobMatch:
    match = await JobMatchRepository(db_session).create(job_id=job_id, worker_id=worker_id, status=status)
    await db_session.commit()
    return match


async def _seed_payment(db_session: AsyncSession, match_id: uuid.UUID, *, amount: Decimal = Decimal("1500.00")):
    payment = await PaymentRepository(db_session).create(
        match_id=match_id,
        amount=amount,
        platform_fee=Decimal("0.00"),
        escrow_status="not_started",
        status="captured",
        razorpay_order_id="order_seed",
        razorpay_payment_id="pay_seed",
    )
    await db_session.commit()
    return payment


async def _seed_verification(db_session: AsyncSession, match_id: uuid.UUID):
    verification = await CompletionVerificationRepository(db_session).create(
        match_id=match_id, method="dual_confirmation"
    )
    await db_session.commit()
    return verification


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
# Confirm
# =====================================================================


async def test_unrelated_user_cannot_confirm_completion(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    unrelated = await _seed_user(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)
    await _seed_verification(db_session, match.match_id)
    _authenticate_as(unrelated, db_session)
    try:
        async with await _client() as client:
            response = await client.post(f"/api/v1/applications/{match.match_id}/completion/confirm")
    finally:
        await _teardown()
    assert response.status_code == 403


async def test_worker_confirm_alone_does_not_complete_or_release(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)
    await _seed_verification(db_session, match.match_id)
    await _seed_payment(db_session, match.match_id)
    _authenticate_as(worker, db_session)
    try:
        async with await _client() as client:
            response = await client.post(f"/api/v1/applications/{match.match_id}/completion/confirm")
    finally:
        await _teardown()
    assert response.status_code == 200
    body = response.json()
    assert body["worker_confirmed"] is True
    assert body["hiring_party_confirmed"] is False

    persisted_match = await JobMatchRepository(db_session).get_by_id(match.match_id)
    assert persisted_match is not None
    assert persisted_match.status == "in_progress"  # unchanged - not complete yet

    payment = await PaymentRepository(db_session).get_by_match(match.match_id)
    assert payment is not None
    assert payment.escrow_status == "not_started"  # unchanged - not released yet


async def test_both_sides_confirming_completes_job_and_releases_payment(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)
    await _seed_verification(db_session, match.match_id)
    await _seed_payment(db_session, match.match_id, amount=Decimal("1500.00"))

    _authenticate_as(worker, db_session)
    try:
        async with await _client() as client:
            first = await client.post(f"/api/v1/applications/{match.match_id}/completion/confirm")
    finally:
        await _teardown()
    assert first.status_code == 200
    assert first.json()["hiring_party_confirmed"] is False

    _authenticate_as(business, db_session)
    try:
        async with await _client() as client:
            second = await client.post(f"/api/v1/applications/{match.match_id}/completion/confirm")
    finally:
        await _teardown()
    assert second.status_code == 200
    body = second.json()
    assert body["worker_confirmed"] is True
    assert body["hiring_party_confirmed"] is True

    # JobMatch -> completed
    persisted_match = await JobMatchRepository(db_session).get_by_id(match.match_id)
    assert persisted_match is not None
    assert persisted_match.status == "completed"

    # Connection recorded
    connection = await ConnectionRepository(db_session).get_by_pair(worker.user_id, business.user_id)
    assert connection is not None
    assert connection.jobs_completed == 1

    # Payment escrow released (ledger-only - see PaymentService.release_escrow)
    payment = await PaymentRepository(db_session).get_by_match(match.match_id)
    assert payment is not None
    assert payment.escrow_status == "released"
    assert payment.release_date is not None

    # Payout history row recorded for the worker
    payouts = await WithdrawalRepository(db_session).list_by_worker(worker.user_id)
    matching = [w for w in payouts if w.match_id == match.match_id]
    assert len(matching) == 1
    assert matching[0].amount == Decimal("1500.00")
    assert matching[0].status == "queued"


async def test_confirming_twice_from_the_same_side_is_a_no_op(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)
    await _seed_verification(db_session, match.match_id)
    await _seed_payment(db_session, match.match_id)

    _authenticate_as(worker, db_session)
    try:
        async with await _client() as client:
            first = await client.post(f"/api/v1/applications/{match.match_id}/completion/confirm")
            second = await client.post(f"/api/v1/applications/{match.match_id}/completion/confirm")
    finally:
        await _teardown()
    assert first.status_code == 200
    assert second.status_code == 200
    assert second.json()["worker_confirmed"] is True
    assert second.json()["hiring_party_confirmed"] is False

    persisted_match = await JobMatchRepository(db_session).get_by_id(match.match_id)
    assert persisted_match is not None
    assert persisted_match.status == "in_progress"


# =====================================================================
# View
# =====================================================================


async def test_view_completion_requires_being_a_party_to_the_hire(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    other_worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)
    await _seed_verification(db_session, match.match_id)
    _authenticate_as(other_worker, db_session)
    try:
        async with await _client() as client:
            response = await client.get(f"/api/v1/applications/{match.match_id}/completion")
    finally:
        await _teardown()
    assert response.status_code == 403


async def test_business_can_view_completion(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)
    await _seed_verification(db_session, match.match_id)
    _authenticate_as(business, db_session)
    try:
        async with await _client() as client:
            response = await client.get(f"/api/v1/applications/{match.match_id}/completion")
    finally:
        await _teardown()
    assert response.status_code == 200
    assert response.json()["worker_confirmed"] is False
