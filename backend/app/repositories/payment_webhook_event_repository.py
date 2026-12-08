"""Data access for PAYMENT_WEBHOOK_EVENT.

Source: app/models/payment_webhook_event.py. `create()` (inherited from
BaseRepository) is the only method this repository needs -
PaymentService.handle_webhook calls it first and treats the resulting
`DuplicateRecordError` (razorpay_event_id is UNIQUE) as "already
processed," never a real error - see its own docstring.
"""

from app.models.payment_webhook_event import PaymentWebhookEvent
from app.repositories.base import BaseRepository


class PaymentWebhookEventRepository(BaseRepository[PaymentWebhookEvent]):
    model = PaymentWebhookEvent
