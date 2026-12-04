"""Agregador de rotas da API v1."""

from fastapi import APIRouter

from app.api.v1 import addresses, auth, cart, clickout, engagement, search

api_v1_router = APIRouter(prefix="/v1")
api_v1_router.include_router(auth.router)
api_v1_router.include_router(addresses.router)
api_v1_router.include_router(search.router)
api_v1_router.include_router(cart.router)
api_v1_router.include_router(clickout.router)
api_v1_router.include_router(engagement.router)
