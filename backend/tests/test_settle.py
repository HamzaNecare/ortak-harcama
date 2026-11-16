from itertools import combinations

import pytest
from hypothesis import assume, given, settings
from hypothesis import strategies as st

from app.services.settle import (
    MAX_EXACT,
    Transfer,
    _greedy,
    net_balances,
    pairwise_debts,
    simplify,
)


def _apply(balances, transfers):
    after = dict(balances)
    for t in transfers:
        after[t.debtor] += t.amount
        after[t.creditor] -= t.amount
    return after


def _optimum_by_brute_force(balances) -> int:
    """Bağımsız doğrulama: tüm bölümlemeleri deneyerek en az transfer sayısı."""
    people = [k for k, v in balances.items() if v != 0]

    def max_groups(rest: tuple) -> int:
        if not rest:
            return 0
        first, others = rest[0], rest[1:]
        best = 0
        # first'ü içeren her sıfır toplamlı alt kümeyi dene
        for r in range(len(others) + 1):
            for combo in combinations(others, r):
                if balances[first] + sum(balances[p] for p in combo) == 0:
                    remaining = tuple(p for p in others if p not in combo)
                    best = max(best, 1 + max_groups(remaining))
        return best

    return len(people) - max_groups(tuple(people))


@st.composite
def balanced(draw, max_people=MAX_EXACT, max_amount=100_000):
    n = draw(st.integers(1, max_people))
    values = draw(st.lists(st.integers(-max_amount, max_amount), min_size=n, max_size=n))
    values.append(-sum(values))  # toplam sıfır
    return {f"k{i:02d}": v for i, v in enumerate(values)}


# ------------------------------------------------------------------ örnekler

def test_example_three_friends():
    # Ayşe 300 ödedi (üçe), Can 90 ödedi (üçe): Ayşe +240, Can −10, Ece −130... kontrol:
    net = net_balances([
        ("ayse", {"ayse": 100, "can": 100, "ece": 100}),
        ("can", {"ayse": 30, "can": 30, "ece": 30}),
    ])
    assert net == {"ayse": 170, "can": -40, "ece": -130}
    assert simplify(net) == [Transfer("ece", "ayse", 130), Transfer("can", "ayse", 40)]


def test_simplification_finds_zero_sum_subgroups():
    """Açgözlü 4 transfer yapar; en iyisi 3'tür ({a,c} ve {b,d,e} ayrı kapanır)."""
    balances = {"a": 5, "b": 6, "c": -5, "d": -4, "e": -2}
    assert len(simplify(balances)) == 3
    assert _apply(balances, simplify(balances)) == dict.fromkeys(balances, 0)


def test_greedy_can_be_worse_than_optimal():
    """Açgözlü önce e(−10) ↔ c(+9) eşler ve {a,b} çiftini bozar: 4 transfer.
    En iyisi: a→b 6 ayrı, e→c 9 + e→d 1 → 3 transfer."""
    balances = {"a": -6, "b": 6, "c": 9, "d": 1, "e": -10}
    assert len(simplify(balances)) == _optimum_by_brute_force(balances) == 3
    assert len(_greedy(balances)) == 4


def test_all_settled_returns_nothing():
    assert simplify({"a": 0, "b": 0}) == []
    assert simplify({}) == []


def test_unbalanced_input_rejected():
    with pytest.raises(ValueError):
        simplify({"a": 5, "b": -4})


def test_pairwise_nets_opposite_debts():
    # Ayşe Can için 50 ödedi, Can Ayşe için 20 ödedi → Can Ayşe'ye 30 borçlu
    debts = pairwise_debts([
        ("ayse", {"ayse": 50, "can": 50}),
        ("can", {"ayse": 20, "can": 20}),
    ])
    assert debts == [Transfer("can", "ayse", 30)]


def test_payments_reduce_debts():
    expenses = [("ayse", {"ayse": 50, "can": 50})]
    payments = [("can", "ayse", 30)]
    assert net_balances(expenses, payments) == {"ayse": 20, "can": -20}
    assert pairwise_debts(expenses, payments) == [Transfer("can", "ayse", 20)]
    # Tamamı ödenince borç kalmaz
    assert pairwise_debts(expenses, [("can", "ayse", 50)]) == []


# ----------------------------------------------------------- özellik testleri

@settings(max_examples=1000, deadline=None)
@given(balances=balanced())
def test_transfers_settle_everything(balances):
    transfers = simplify(balances)
    assert _apply(balances, transfers) == dict.fromkeys(balances, 0)
    nonzero = sum(1 for v in balances.values() if v)
    assert len(transfers) <= max(nonzero - 1, 0)
    for t in transfers:
        assert t.amount > 0
        assert t.debtor != t.creditor
        assert balances[t.debtor] < 0 < balances[t.creditor]  # yalnızca borçlu → alacaklı


@settings(max_examples=300, deadline=None)
@given(balances=balanced(max_people=6, max_amount=20))
def test_exact_solution_is_optimal(balances):
    """Küçük tutarlar sıfır toplamlı alt grupları sık üretir; DP en iyiyi bulmalı."""
    assert len(simplify(balances)) == _optimum_by_brute_force(balances)


@settings(max_examples=300, deadline=None)
@given(balances=balanced(max_people=MAX_EXACT, max_amount=50))
def test_never_worse_than_greedy(balances):
    assert len(simplify(balances)) <= len(_greedy({k: v for k, v in balances.items() if v}))


@settings(max_examples=200, deadline=None)
@given(balances=balanced(max_people=40))
def test_large_groups_fall_back_to_greedy(balances):
    assume(sum(1 for v in balances.values() if v) > MAX_EXACT)
    transfers = simplify(balances)
    assert _apply(balances, transfers) == dict.fromkeys(balances, 0)


@st.composite
def ledger(draw):
    ppl = [f"p{i}" for i in range(draw(st.integers(2, 6)))]
    expenses = []
    for _ in range(draw(st.integers(0, 10))):
        payer = draw(st.sampled_from(ppl))
        sharers = draw(st.lists(st.sampled_from(ppl), min_size=1, unique=True))
        expenses.append((payer, {p: draw(st.integers(0, 10_000)) for p in sharers}))
    payments = [
        (a, b, draw(st.integers(1, 5_000)))
        for a, b in draw(
            st.lists(st.tuples(st.sampled_from(ppl), st.sampled_from(ppl)), max_size=4)
        )
        if a != b
    ]
    return expenses, payments


@settings(max_examples=1000, deadline=None)
@given(data=ledger())
def test_pairwise_and_simplified_agree_with_net_balances(data):
    """Asıl borçlar da, sadeleştirilmiş plan da aynı net bakiyeleri kapatır."""
    expenses, payments = data
    net = net_balances(expenses, payments)
    assert sum(net.values()) == 0
    for transfers in (pairwise_debts(expenses, payments), simplify(net)):
        assert _apply(net, transfers) == dict.fromkeys(net, 0)
