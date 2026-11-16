"""Bölüşme motoru.

Tüm tutarlar KURUŞ cinsinden tamsayıdır; kayan noktalı sayı kullanılmaz.
Temel değişmez: kişilerin payları toplamı her zaman bölüşülen tutara eşittir.

Artan kuruşlar "en büyük kalan" (Hamilton) yöntemiyle dağıtılır:
her pay önce aşağı yuvarlanır, kalan kuruşlar kesirli kısmı en büyük olanlara
birer birer verilir. Eşitlikte sıralama anahtarın metin karşılığına göredir
(deterministik; aynı girdi her zaman aynı sonucu verir).

Bu modülün Dart karşılığı: app/lib/features/expenses/split.dart
İkisi testdata/split_vectors.json üzerinden birbirine karşı doğrulanır.
"""

from collections.abc import Hashable, Mapping, Sequence
from dataclasses import dataclass, field


class SplitError(ValueError):
    """Bölüşme girdisi geçersiz; mesaj kullanıcıya gösterilebilir."""


def allocate[K: Hashable](amount: int, weights: Mapping[K, int]) -> dict[K, int]:
    """`amount` kuruşu `weights` oranlarında, hiç kuruş kaybetmeden dağıtır."""
    if amount < 0:
        raise SplitError("Tutar negatif olamaz")
    if not weights:
        raise SplitError("En az bir kişi seçilmeli")
    if any(w <= 0 for w in weights.values()):
        raise SplitError("Oranlar pozitif olmalı")

    total_weight = sum(weights.values())
    keys = sorted(weights, key=str)
    shares = {k: amount * weights[k] // total_weight for k in keys}
    remainder = amount - sum(shares.values())
    # Kesirli kısım = (amount * w) mod W; büyükten küçüğe, eşitlikte anahtar sırası
    by_fraction = sorted(keys, key=lambda k: (-(amount * weights[k] % total_weight), str(k)))
    for k in by_fraction[:remainder]:
        shares[k] += 1
    return shares


def split_equal[K: Hashable](amount: int, people: Sequence[K]) -> dict[K, int]:
    if len(set(people)) != len(people):
        raise SplitError("Aynı kişi birden fazla seçilmiş")
    return allocate(amount, dict.fromkeys(people, 1))


def split_ratio[K: Hashable](amount: int, weights: Mapping[K, int]) -> dict[K, int]:
    return allocate(amount, weights)


@dataclass(frozen=True)
class Item[K: Hashable]:
    """Fiş kalemi: tutarı ve onu paylaşan kişilerin ağırlıkları."""

    line_total: int
    weights: Mapping[K, int] = field(default_factory=dict)


def split_itemized[K: Hashable](
    items: Sequence[Item[K]], discount: int = 0, service: int = 0
) -> dict[K, int]:
    """Ürün bazında bölüşme.

    1. Her kalem, paylaşan kişiler arasında ağırlıklarına göre dağıtılır → ara toplamlar.
    2. İndirim ve servis ücreti, kişilerin ara toplamlarına orantılı dağıtılır.
    Sonuç: ara toplam − indirim payı + servis payı. Hiçbir pay negatif olmaz.
    """
    if not items:
        raise SplitError("En az bir kalem eklenmeli")
    if discount < 0 or service < 0:
        raise SplitError("İndirim ve servis ücreti negatif olamaz")

    subtotals: dict[K, int] = {}
    for item in items:
        if item.line_total < 0:
            raise SplitError("Kalem tutarı negatif olamaz")
        for person, amount in allocate(item.line_total, item.weights).items():
            subtotals[person] = subtotals.get(person, 0) + amount

    subtotal = sum(subtotals.values())
    if discount > subtotal:
        raise SplitError("İndirim, kalemlerin toplamından büyük olamaz")

    payers = {k: v for k, v in subtotals.items() if v > 0}
    if service and not payers:
        raise SplitError("Servis ücreti için en az bir kalemin tutarı olmalı")
    discount_shares = allocate(discount, payers) if discount else {}
    service_shares = allocate(service, payers) if service else {}

    shares = {
        k: subtotals[k] - discount_shares.get(k, 0) + service_shares.get(k, 0)
        for k in subtotals
    }
    assert sum(shares.values()) == subtotal - discount + service
    return shares
