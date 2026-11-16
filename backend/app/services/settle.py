"""Bakiye ve borç sadeleştirme.

Net bakiye (kişi başına, kuruş):
    ödediği harcamalar − kendi payları + gönderdiği ödemeler − aldığı ödemeler
Pozitif → alacaklı (başkaları ona borçlu), negatif → borçlu. Grup toplamı her zaman 0'dır.

Sadeleştirme: borçları EN AZ sayıda transferle kapatmak kuvvetli anlamda NP-zordur
(Pătcaş, 2012). En az transfer sayısı = (bakiyesi sıfır olmayan kişi sayısı) −
(bu kişilerin, her birinin toplamı sıfır olan en fazla kaç ayrık gruba bölünebildiği)
(Pătcaş ve Bartha, 2019). Arkadaş grupları küçük olduğundan:
  - n ≤ MAX_EXACT: alt küme dinamik programlamayla KESİN en iyi çözüm, O(2ⁿ·n)
  - n > MAX_EXACT: açgözlü yöntem, en fazla n−1 transfer (en iyiye yakın, garanti değil)
"""

from collections.abc import Hashable, Iterable, Mapping
from dataclasses import dataclass

MAX_EXACT = 15  # 2^15 · 15 ≈ 490 bin adım; ölçülen en kötü süre ~40 ms


@dataclass(frozen=True, order=True)
class Transfer[K: Hashable]:
    debtor: K
    creditor: K
    amount: int


def net_balances[K: Hashable](
    expenses: Iterable[tuple[K, Mapping[K, int]]],
    payments: Iterable[tuple[K, K, int]] = (),
) -> dict[K, int]:
    """expenses: (ödeyen, kişi → pay)
    payments: (gönderen, alan, tutar) — yalnızca başarılı olanlar
    """
    net: dict[K, int] = {}
    for payer, shares in expenses:
        net[payer] = net.get(payer, 0) + sum(shares.values())
        for person, share in shares.items():
            net[person] = net.get(person, 0) - share
    for sender, receiver, amount in payments:
        net[sender] = net.get(sender, 0) + amount
        net[receiver] = net.get(receiver, 0) - amount
    assert sum(net.values()) == 0
    return net


def pairwise_debts[K: Hashable](
    expenses: Iterable[tuple[K, Mapping[K, int]]],
    payments: Iterable[tuple[K, K, int]] = (),
) -> list[Transfer[K]]:
    """Asıl borç ilişkileri: her harcamada paylaşan → ödeyen; her kişi çifti için netleştirilir.

    Sadeleştirme kimin kime ödeyeceğini değiştirebildiği için kullanıcıya bu görünüm de sunulur.
    """
    owes: dict[tuple[K, K], int] = {}

    def add(debtor: K, creditor: K, amount: int) -> None:
        if debtor != creditor and amount:
            owes[(debtor, creditor)] = owes.get((debtor, creditor), 0) + amount

    for payer, shares in expenses:
        for person, share in shares.items():
            add(person, payer, share)
    for sender, receiver, amount in payments:
        add(receiver, sender, amount)  # ödeme, ters yönde bir borç gibi netleşir

    result: list[Transfer[K]] = []
    seen: set[frozenset] = set()
    for a, b in owes:
        pair = frozenset((a, b))
        if pair in seen:
            continue
        seen.add(pair)
        diff = owes.get((a, b), 0) - owes.get((b, a), 0)
        if diff > 0:
            result.append(Transfer(a, b, diff))
        elif diff < 0:
            result.append(Transfer(b, a, -diff))
    return sorted(result, key=lambda t: (str(t.debtor), str(t.creditor)))


def _greedy[K: Hashable](balances: Mapping[K, int]) -> list[Transfer[K]]:
    """En büyük borçlu ↔ en büyük alacaklı. Her adım en az bir kişiyi sıfırlar → ≤ n−1 transfer."""
    debtors = sorted(((-v, str(k), k) for k, v in balances.items() if v < 0), reverse=True)
    creditors = sorted(((v, str(k), k) for k, v in balances.items() if v > 0), reverse=True)
    d = [[amt, key] for amt, _, key in debtors]
    c = [[amt, key] for amt, _, key in creditors]
    transfers: list[Transfer[K]] = []
    i = j = 0
    while i < len(d) and j < len(c):
        amount = min(d[i][0], c[j][0])
        transfers.append(Transfer(d[i][1], c[j][1], amount))
        d[i][0] -= amount
        c[j][0] -= amount
        if d[i][0] == 0:
            i += 1
        if c[j][0] == 0:
            j += 1
    return transfers


def _max_zero_sum_partition[K: Hashable](
    people: list[K], balances: Mapping[K, int]
) -> list[list[K]]:
    """Kişileri, her birinin toplamı sıfır olan EN FAZLA sayıda ayrık gruba böler.

    dp[mask] = mask içindeki kişilerin bir sıralamasında, toplamı sıfır olan önek sayısının
    en büyüğü. Önekler sıfır toplamlı grupları belirler.
    """
    n = len(people)
    values = [balances[p] for p in people]
    full = (1 << n) - 1
    sums = [0] * (1 << n)
    dp = [0] * (1 << n)
    for mask in range(1, full + 1):
        low = (mask & -mask).bit_length() - 1
        sums[mask] = sums[mask & (mask - 1)] + values[low]
        best = 0
        m = mask
        while m:
            bit = m & -m
            best = max(best, dp[mask ^ bit])
            m ^= bit
        dp[mask] = best + (1 if sums[mask] == 0 else 0)

    # Geri izleme: tam kümeden, dp'yi koruyarak kişileri teker teker çıkar
    order: list[int] = []
    mask = full
    while mask:
        need = dp[mask] - (1 if sums[mask] == 0 else 0)
        m = mask
        while m:
            bit = m & -m
            if dp[mask ^ bit] == need:
                order.append(bit.bit_length() - 1)
                mask ^= bit
                break
            m ^= bit
    order.reverse()  # ekleme sırası

    groups: list[list[K]] = []
    current: list[K] = []
    running = 0
    for idx in order:
        current.append(people[idx])
        running += values[idx]
        if running == 0:
            groups.append(current)
            current = []
    assert not current and len(groups) == dp[full]
    return groups


def simplify[K: Hashable](balances: Mapping[K, int]) -> list[Transfer[K]]:
    """Net bakiyeleri kapatan transfer listesi (n ≤ MAX_EXACT için en az sayıda)."""
    if sum(balances.values()) != 0:
        raise ValueError("Bakiyeler toplamı sıfır olmalı")
    people = sorted((k for k, v in balances.items() if v != 0), key=str)
    if not people:
        return []
    if len(people) > MAX_EXACT:
        return _greedy({p: balances[p] for p in people})

    transfers: list[Transfer[K]] = []
    for group in _max_zero_sum_partition(people, balances):
        transfers.extend(_greedy({p: balances[p] for p in group}))
    return sorted(transfers, key=lambda t: (-t.amount, str(t.debtor), str(t.creditor)))
