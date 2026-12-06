from functools import lru_cache

from app.core.config import get_settings
from app.payments.provider import PaymentProvider, SimulatedBank


@lru_cache
def get_provider() -> PaymentProvider:
    """Etkin ödeme sağlayıcısı. Lisanslı bir sağlayıcıya geçişte yalnızca burası değişir."""
    return SimulatedBank(get_settings().payment_webhook_secret)
