"""Bölüşme motoru testleri.

Başarı ölçütü (öneri formu, madde 6/2): "tüm bölüşme senaryolarında kişi paylarının
toplamı fiş toplamına kuruşu kuruşuna eşit". Özellik tabanlı testler her biri
1.000 rastgele senaryo üretir.
"""

import json
from fractions import Fraction
from pathlib import Path

import pytest
from hypothesis import given, settings
from hypothesis import strategies as st

from app.services.split import (
    Item,
    SplitError,
    allocate,
    split_equal,
    split_itemized,
    split_ratio,
)

VECTORS = Path(__file__).resolve().parents[2] / "testdata" / "split_vectors.json"
MAX_KURUS = 10**10  # 100 milyon TL

people = st.lists(
    st.text("abcdefghij", min_size=1, max_size=3), min_size=1, max_size=12, unique=True
)
amounts = st.integers(min_value=0, max_value=MAX_KURUS)
weight = st.integers(min_value=1, max_value=1000)


# ---------------------------------------------------------------- örnek senaryolar

def test_ten_lira_three_ways():
    """Fowler'ın örneği: 10 TL üç kişiye 3,34 + 3,33 + 3,33."""
    assert sorted(split_equal(1000, ["a", "b", "c"]).values(), reverse=True) == [334, 333, 333]


def test_largest_remainder_goes_to_largest_fraction():
    # 100 kuruş, oranlar 1:1:1:2 → kotalar 20, 20, 20, 40 (tam bölünür)
    assert split_ratio(100, {"a": 1, "b": 1, "c": 1, "d": 2}) == {
        "a": 20, "b": 20, "c": 20, "d": 40
    }
    # 10 kuruş, oranlar 2:3:5 kotalar 2, 3, 5
    assert split_ratio(10, {"a": 2, "b": 3, "c": 5}) == {"a": 2, "b": 3, "c": 5}
    # 7 kuruş, 1:2 → kotalar 2,33 ve 4,67 → artan kuruş b'ye
    assert split_ratio(7, {"a": 1, "b": 2}) == {"a": 2, "b": 5}


def test_tie_break_is_deterministic():
    assert split_equal(1, ["c", "a", "b"]) == {"a": 1, "b": 0, "c": 0}
    assert split_equal(2, ["c", "a", "b"]) == {"a": 1, "b": 1, "c": 0}


def test_restaurant_bill_with_discount_and_service():
    """Ayşe: lahmacun + ayran, Can: kebap, ikisi ortak salata; %10 indirim, 30 TL servis."""
    items = [
        Item(12000, {"ayse": 1}),         # lahmacun 120,00
        Item(2500, {"ayse": 1}),          # ayran 25,00
        Item(28000, {"can": 1}),          # kebap 280,00
        Item(9000, {"ayse": 1, "can": 1}),  # salata 90,00 (yarı yarıya)
    ]
    shares = split_itemized(items, discount=5150, service=3000)
    # Ara toplamlar: Ayşe 190,00, Can 325,00 (toplam 515,00)
    # İndirim 51,50 → Ayşe 19,00, Can 32,50 ; Servis 30,00 → Ayşe 11,07, Can 18,93
    assert shares == {"ayse": 19000 - 1900 + 1107, "can": 32500 - 3250 + 1893}
    assert sum(shares.values()) == 51500 - 5150 + 3000


def test_full_discount_leaves_zero_shares():
    shares = split_itemized([Item(500, {"a": 1}), Item(300, {"b": 1})], discount=800)
    assert shares == {"a": 0, "b": 0}


def test_errors():
    with pytest.raises(SplitError):
        allocate(100, {})
    with pytest.raises(SplitError):
        allocate(-1, {"a": 1})
    with pytest.raises(SplitError):
        allocate(100, {"a": 0})
    with pytest.raises(SplitError):
        split_equal(100, ["a", "a"])
    with pytest.raises(SplitError):
        split_itemized([])
    with pytest.raises(SplitError):
        split_itemized([Item(100, {"a": 1})], discount=101)
    with pytest.raises(SplitError):
        split_itemized([Item(100, {})])
    with pytest.raises(SplitError):
        split_itemized([Item(0, {"a": 1})], service=100)


# --------------------------------------------------------- özellik tabanlı testler

weight_maps = people.flatmap(lambda ks: st.fixed_dictionaries({k: weight for k in ks}))


@settings(max_examples=1000, deadline=None)
@given(amount=amounts, weights=weight_maps)
def test_allocate_properties(amount, weights):
    shares = allocate(amount, weights)
    total_w = sum(weights.values())

    # 1) Kuruşu kuruşuna toplam
    assert sum(shares.values()) == amount
    # 2) Her pay kendi kotasından 1 kuruştan az sapar (hiç kimse fazladan > 1 kuruş ödemez)
    for k, s in shares.items():
        assert abs(Fraction(s) - Fraction(amount * weights[k], total_w)) < 1
    # 3) Negatif pay yok
    assert all(s >= 0 for s in shares.values())
    # 4) Deterministik
    assert allocate(amount, dict(reversed(list(weights.items())))) == shares


@settings(max_examples=1000, deadline=None)
@given(amount=amounts, ppl=people)
def test_equal_split_differs_by_at_most_one_kurus(amount, ppl):
    shares = split_equal(amount, ppl)
    assert sum(shares.values()) == amount
    assert max(shares.values()) - min(shares.values()) <= 1


@st.composite
def itemized_scenario(draw):
    ppl = draw(people)
    items = []
    for _ in range(draw(st.integers(1, 15))):
        assignees = draw(st.lists(st.sampled_from(ppl), min_size=1, unique=True))
        items.append(
            Item(
                draw(st.integers(0, 10**8)),
                {p: draw(st.integers(1, 5)) for p in assignees},
            )
        )
    subtotal = sum(i.line_total for i in items)
    discount = draw(st.integers(0, subtotal))
    service = draw(st.integers(0, 10**7)) if subtotal > 0 else 0
    return items, discount, service


@settings(max_examples=1000, deadline=None)
@given(scenario=itemized_scenario())
def test_itemized_shares_always_sum_to_receipt_total(scenario):
    items, discount, service = scenario
    shares = split_itemized(items, discount=discount, service=service)
    subtotal = sum(i.line_total for i in items)

    assert sum(shares.values()) == subtotal - discount + service
    assert all(s >= 0 for s in shares.values())
    # Yalnızca kalem paylaşan kişiler pay alır
    assert set(shares) == {p for i in items for p in i.weights}


# ------------------------------------------------- Python ↔ Dart ortak test vektörleri

def _run_vector(case):
    match case["type"]:
        case "EQUAL":
            return split_equal(case["amount"], case["people"])
        case "RATIO":
            return split_ratio(case["amount"], case["weights"])
        case "ITEMIZED":
            items = [Item(i["line_total"], i["weights"]) for i in case["items"]]
            return split_itemized(items, case["discount"], case["service"])
    raise AssertionError(case["type"])


def test_shared_vectors_match():
    """Dart tarafı (app/test/split_test.dart) aynı dosyayı aynı sonuçlarla doğrular."""
    cases = json.loads(VECTORS.read_text(encoding="utf-8"))["cases"]
    assert len(cases) >= 100
    for i, case in enumerate(cases):
        assert _run_vector(case) == case["expected"], f"vektör #{i}"
