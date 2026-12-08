"""Aggregator for all v1 API endpoint routers."""

from fastapi import APIRouter

from app.api.v1.endpoints import (
    applications,
    businesses,
    check_ins,
    completion_verifications,
    device_tokens,
    job_categories,
    jobs,
    messages,
    notifications,
    payments,
    users,
    workers,
)

api_router = APIRouter()
api_router.include_router(users.router)
api_router.include_router(workers.router)
api_router.include_router(businesses.router)
api_router.include_router(jobs.router)
api_router.include_router(applications.router)
api_router.include_router(job_categories.router)
api_router.include_router(device_tokens.router)
api_router.include_router(notifications.router)
api_router.include_router(messages.router)
api_router.include_router(payments.router)
api_router.include_router(check_ins.router)
api_router.include_router(completion_verifications.router)
