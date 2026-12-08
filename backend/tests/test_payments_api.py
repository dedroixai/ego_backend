"""Integration tests for the Payment API (POST /api/v1/payments,
POST /api/v1/payments/{id}/confirm, POST /api/v1/payments/{id}/retry,
GET /api/v1/applications/{id}/payment, POST /api/v1/payments/webhook/razorpay).

Mirrors the strategy established in tests/test_applications_api.py.
Skipped automatically if TEST_DATABASE_URL isn't configured; never touches
Supabase DATABASE_URL. All Razorpay SDK calls are mocked - these tests
must never make a real network call, even against Razorpay's test mode.
"""

import uuid
from decimal import Decimal
from unittest.mock import patch

from httpx import ASGITransport, AsyncClient
from sqlalchemy.ext.asyncio import AsyncSession

from app.auth.dependencies import get_current_user
from app.db.dependencies import get_db
from app.main import app
from app.models.job import Job
from app.models.job_match import JobMatch
from app.models.user import User
from app.repositories.business_repository import HiringPartyRepository
from app.repositories.job_category_repository import JobCategoryRepository
from app.repositories.job_match_repository import JobMatchRepository
from app.repositories.job_repository import JobRepository
from app.repositories.payment_repository import PaymentRepository
from app.repositories.payment_webhook_event_repository import PaymentWebhookEventRepository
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
    db_session: AsyncSession, job_id: uuid.UUID, worker_id: uuid.UUID, *, status: str = "accepted"
) -> JobMatch:
    match = await JobMatchRepository(db_session).create(job_id=job_id, worker_id=worker_id, status=status)
    await db_session.commit()
    return match


def _authenticate_as(user: User, db_session: AsyncSession) -> None:
    async def override_get_current_user() -> User:
        return user

    async def override_get_db() -> AsyncSession:
        return db_session

    app.dependency_overrides[get_current_user] = override_get_current_user
    app.dependency_overrides[get_db] = override_get_db


def _override_db_only(db_session: AsyncSession) -> None:
    """The webhook route has no Firebase auth dependency at all - only
    get_db needs overriding for it to see the test's session."""

    async def override_get_db() -> AsyncSession:
        return db_session

    app.dependency_overrides[get_db] = override_get_db


async def _client() -> AsyncClient:
    return AsyncClient(transport=ASGITransport(app=app), base_url="http://testserver")


async def _teardown() -> None:
    app.dependency_overrides.clear()


_FAKE_ORDER = {"id": "order_fake123"}


# =====================================================================
# Create order
# =====================================================================


async def test_worker_cannot_create_payment_order(db_session: AsyncSession) -> None:
    """A Worker (no Business profile) must never reach a Business-only
    endpoint - same precedent as test_applications_api.py's equivalent."""
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)
    _authenticate_as(worker, db_session)
    try:
        async with await _client() as client:
            response = await client.post("/api/v1/payments", json={"match_id": str(match.match_id)})
    finally:
        await _teardown()
    assert response.status_code == 403


async def test_only_the_hiring_party_can_create_payment_order(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    other_business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)
    _authenticate_as(other_business, db_session)
    try:
        async with await _client() as client:
            response = await client.post("/api/v1/payments", json={"match_id": str(match.match_id)})
    finally:
        await _teardown()
    assert response.status_code == 403


async def test_cannot_create_payment_for_a_pending_application(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id, status="pending")
    _authenticate_as(business, db_session)
    try:
        async with await _client() as client:
            response = await client.post("/api/v1/payments", json={"match_id": str(match.match_id)})
    finally:
        await _teardown()
    assert response.status_code == 409


async def test_business_can_create_payment_order_for_accepted_match(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)
    _authenticate_as(business, db_session)
    try:
        with patch("app.integrations.razorpay_client.create_order", return_value=_FAKE_ORDER) as mock_create:
            async with await _client() as client:
                response = await client.post("/api/v1/payments", json={"match_id": str(match.match_id)})
    finally:
        await _teardown()

    assert response.status_code == 201
    body = response.json()
    assert body["razorpay_order_id"] == "order_fake123"
    assert Decimal(body["amount"]) == Decimal("1500.00")
    mock_create.assert_called_once()
    assert mock_create.call_args.kwargs["amount_paise"] == 150000

    persisted = await PaymentRepository(db_session).get_by_match(match.match_id)
    assert persisted is not None
    assert persisted.status == "created"
    assert persisted.escrow_status == "not_started"


async def test_cannot_create_duplicate_payment_for_same_match(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)
    _authenticate_as(business, db_session)
    try:
        with patch("app.integrations.razorpay_client.create_order", return_value=_FAKE_ORDER):
            async with await _client() as client:
                first = await client.post("/api/v1/payments", json={"match_id": str(match.match_id)})
                second = await client.post("/api/v1/payments", json={"match_id": str(match.match_id)})
    finally:
        await _teardown()
    assert first.status_code == 201
    assert second.status_code == 409


# =====================================================================
# Confirm (checkout-callback path)
# =====================================================================


async def test_confirm_rejects_invalid_signature(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)
    _authenticate_as(business, db_session)
    try:
        with patch("app.integrations.razorpay_client.create_order", return_value=_FAKE_ORDER):
            async with await _client() as client:
                create_response = await client.post("/api/v1/payments", json={"match_id": str(match.match_id)})
        payment_id = create_response.json()["payment_id"]

        with patch("app.integrations.razorpay_client.verify_checkout_signature", return_value=False):
            async with await _client() as client:
                response = await client.post(
                    f"/api/v1/payments/{payment_id}/confirm",
                    json={
                        "razorpay_order_id": "order_fake123",
                        "razorpay_payment_id": "pay_fake456",
                        "razorpay_signature": "bad-signature",
                    },
                )
    finally:
        await _teardown()
    assert response.status_code == 422

    persisted = await PaymentRepository(db_session).get_by_match(match.match_id)
    assert persisted is not None
    assert persisted.status == "created"


async def test_confirm_marks_captured_and_holds_payment_on_match(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)
    _authenticate_as(business, db_session)
    try:
        with patch("app.integrations.razorpay_client.create_order", return_value=_FAKE_ORDER):
            async with await _client() as client:
                create_response = await client.post("/api/v1/payments", json={"match_id": str(match.match_id)})
        payment_id = create_response.json()["payment_id"]

        with patch("app.integrations.razorpay_client.verify_checkout_signature", return_value=True):
            async with await _client() as client:
                response = await client.post(
                    f"/api/v1/payments/{payment_id}/confirm",
                    json={
                        "razorpay_order_id": "order_fake123",
                        "razorpay_payment_id": "pay_fake456",
                        "razorpay_signature": "good-signature",
                    },
                )
    finally:
        await _teardown()

    assert response.status_code == 200
    assert response.json()["status"] == "captured"

    persisted_payment = await PaymentRepository(db_session).get_by_match(match.match_id)
    assert persisted_payment is not None
    assert persisted_payment.status == "captured"
    assert persisted_payment.razorpay_payment_id == "pay_fake456"

    persisted_match = await JobMatchRepository(db_session).get_by_id(match.match_id)
    assert persisted_match is not None
    assert persisted_match.status == "payment_held"


# =====================================================================
# Retry
# =====================================================================


async def test_cannot_retry_a_payment_that_has_not_failed(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)
    _authenticate_as(business, db_session)
    try:
        with patch("app.integrations.razorpay_client.create_order", return_value=_FAKE_ORDER):
            async with await _client() as client:
                create_response = await client.post("/api/v1/payments", json={"match_id": str(match.match_id)})
        payment_id = create_response.json()["payment_id"]

        async with await _client() as client:
            response = await client.post(f"/api/v1/payments/{payment_id}/retry")
    finally:
        await _teardown()
    assert response.status_code == 409


# =====================================================================
# Webhook (no Firebase auth - signature-verified instead)
# =====================================================================


def _captured_webhook_payload(*, order_id: str, payment_id: str) -> bytes:
    import json

    return json.dumps(
        {
            "event": "payment.captured",
            "payload": {
                "payment": {
                    "entity": {"id": payment_id, "order_id": order_id, "created_at": 1700000000}
                }
            },
        }
    ).encode("utf-8")


def _failed_webhook_payload(*, order_id: str, payment_id: str) -> bytes:
    import json

    return json.dumps(
        {
            "event": "payment.failed",
            "payload": {
                "payment": {
                    "entity": {"id": payment_id, "order_id": order_id, "created_at": 1700000001}
                }
            },
        }
    ).encode("utf-8")


async def test_webhook_rejects_invalid_signature(db_session: AsyncSession) -> None:
    _override_db_only(db_session)
    try:
        with patch("app.integrations.razorpay_client.verify_webhook_signature", return_value=False):
            async with await _client() as client:
                response = await client.post(
                    "/api/v1/payments/webhook/razorpay",
                    content=_captured_webhook_payload(order_id="order_x", payment_id="pay_x"),
                    headers={"X-Razorpay-Signature": "bad", "X-Razorpay-Event-Id": str(uuid.uuid4())},
                )
    finally:
        await _teardown()
    assert response.status_code == 422


async def test_webhook_captures_payment_and_holds_match(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)

    _authenticate_as(business, db_session)
    try:
        with patch("app.integrations.razorpay_client.create_order", return_value=_FAKE_ORDER):
            async with await _client() as client:
                await client.post("/api/v1/payments", json={"match_id": str(match.match_id)})
    finally:
        await _teardown()

    event_id = str(uuid.uuid4())
    _override_db_only(db_session)
    try:
        with patch("app.integrations.razorpay_client.verify_webhook_signature", return_value=True):
            async with await _client() as client:
                response = await client.post(
                    "/api/v1/payments/webhook/razorpay",
                    content=_captured_webhook_payload(order_id="order_fake123", payment_id="pay_webhook789"),
                    headers={"X-Razorpay-Signature": "good", "X-Razorpay-Event-Id": event_id},
                )
    finally:
        await _teardown()
    assert response.status_code == 200

    persisted_payment = await PaymentRepository(db_session).get_by_match(match.match_id)
    assert persisted_payment is not None
    assert persisted_payment.status == "captured"
    assert persisted_payment.razorpay_payment_id == "pay_webhook789"

    persisted_match = await JobMatchRepository(db_session).get_by_id(match.match_id)
    assert persisted_match is not None
    assert persisted_match.status == "payment_held"


async def test_webhook_is_idempotent_on_redelivery(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)

    _authenticate_as(business, db_session)
    try:
        with patch("app.integrations.razorpay_client.create_order", return_value=_FAKE_ORDER):
            async with await _client() as client:
                await client.post("/api/v1/payments", json={"match_id": str(match.match_id)})
    finally:
        await _teardown()

    event_id = str(uuid.uuid4())
    payload = _captured_webhook_payload(order_id="order_fake123", payment_id="pay_webhook789")

    _override_db_only(db_session)
    try:
        with patch("app.integrations.razorpay_client.verify_webhook_signature", return_value=True):
            async with await _client() as client:
                first = await client.post(
                    "/api/v1/payments/webhook/razorpay",
                    content=payload,
                    headers={"X-Razorpay-Signature": "good", "X-Razorpay-Event-Id": event_id},
                )
            async with await _client() as client:
                second = await client.post(
                    "/api/v1/payments/webhook/razorpay",
                    content=payload,
                    headers={"X-Razorpay-Signature": "good", "X-Razorpay-Event-Id": event_id},
                )
    finally:
        await _teardown()

    assert first.status_code == 200
    assert second.status_code == 200

    events = await PaymentWebhookEventRepository(db_session).list(limit=100)
    matching = [e for e in events if e.razorpay_event_id == event_id]
    assert len(matching) == 1


async def test_webhook_payment_failed_sets_capture_failed_without_holding_match(db_session: AsyncSession) -> None:
    business = await _seed_business(db_session)
    worker = await _seed_worker(db_session)
    category_id = await _seed_category(db_session)
    job = await _seed_job(db_session, business.user_id, category_id)
    match = await _seed_match(db_session, job.job_id, worker.user_id)

    _authenticate_as(business, db_session)
    try:
        with patch("app.integrations.razorpay_client.create_order", return_value=_FAKE_ORDER):
            async with await _client() as client:
                await client.post("/api/v1/payments", json={"match_id": str(match.match_id)})
    finally:
        await _teardown()

    _override_db_only(db_session)
    try:
        with patch("app.integrations.razorpay_client.verify_webhook_signature", return_value=True):
            async with await _client() as client:
                response = await client.post(
                    "/api/v1/payments/webhook/razorpay",
                    content=_failed_webhook_payload(order_id="order_fake123", payment_id="pay_failed"),
                    headers={"X-Razorpay-Signature": "good", "X-Razorpay-Event-Id": str(uuid.uuid4())},
                )
    finally:
        await _teardown()
    assert response.status_code == 200

    persisted_payment = await PaymentRepository(db_session).get_by_match(match.match_id)
    assert persisted_payment is not None
    assert persisted_payment.status == "capture_failed"

    persisted_match = await JobMatchRepository(db_session).get_by_id(match.match_id)
    assert persisted_match is not None
    assert persisted_match.status == "accepted"  # unchanged - never held on failure
