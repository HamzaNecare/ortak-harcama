"""Türkiye takvimi: "bugün" ve "bu ay" sunucunun saat dilimine göre değişmez.

Türkiye 2016'dan beri yaz saati uygulamıyor, fark her zaman UTC+3. Bu yüzden saat dilimi
veritabanına (tzdata) gerek duymadan sabit fark kullanılır.
"""

from datetime import date, datetime, timedelta, timezone

TURKEY = timezone(timedelta(hours=3))


def today() -> date:
    return datetime.now(TURKEY).date()


def add_months(d: date, n: int) -> date:
    """Ayın ilk günü: `d`nin ayından n ay sonrası (n negatif olabilir)."""
    index = d.year * 12 + (d.month - 1) + n
    return date(index // 12, index % 12 + 1, 1)
