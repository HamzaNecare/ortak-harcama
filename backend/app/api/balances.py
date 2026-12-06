import uuid

from fastapi import APIRouter
from sqlalchemy import select

from app.api.deps import CurrentUser
from app.core.db import DbSession
from app.models import GroupMember, User
from app.schemas.balance import GroupBalances, MemberBalance, TransferOut
from app.schemas.expense import PersonRef
from app.services.ledger import load_ledger
from app.services.membership import require_membership
from app.services.settle import Transfer, net_balances, pairwise_debts, simplify

router = APIRouter(prefix="/groups/{group_id}", tags=["bakiyeler"])


@router.get("/balances")
def get_balances(group_id: uuid.UUID, user: CurrentUser, db: DbSession) -> GroupBalances:
    require_membership(db, group_id, user.id)
    ledger = load_ledger(db, group_id)
    net = net_balances(ledger.expenses, ledger.payments)

    paid: dict[uuid.UUID, int] = {}
    consumed: dict[uuid.UUID, int] = {}
    for payer, shares in ledger.expenses:
        paid[payer] = paid.get(payer, 0) + sum(shares.values())
        for person, share in shares.items():
            consumed[person] = consumed.get(person, 0) + share
    sent: dict[uuid.UUID, int] = {}
    received: dict[uuid.UUID, int] = {}
    for sender, receiver, amount in ledger.payments:
        sent[sender] = sent.get(sender, 0) + amount
        received[receiver] = received.get(receiver, 0) + amount

    member_ids = set(
        db.scalars(select(GroupMember.user_id).where(GroupMember.group_id == group_id))
    )
    everyone = member_ids | net.keys()
    names = dict(db.execute(select(User.id, User.name).where(User.id.in_(everyone))).all())

    def ref(uid: uuid.UUID) -> PersonRef:
        return PersonRef(user_id=uid, name=names.get(uid, "?"))

    def out(transfers: list[Transfer[uuid.UUID]]) -> list[TransferOut]:
        return [
            TransferOut(debtor=ref(t.debtor), creditor=ref(t.creditor), amount_kurus=t.amount)
            for t in transfers
        ]

    members = [
        MemberBalance(
            **ref(uid).model_dump(),
            paid_kurus=paid.get(uid, 0),
            share_kurus=consumed.get(uid, 0),
            sent_kurus=sent.get(uid, 0),
            received_kurus=received.get(uid, 0),
            net_kurus=net.get(uid, 0),
        )
        for uid in everyone
    ]
    members.sort(key=lambda m: (-m.net_kurus, m.name))

    return GroupBalances(
        my_net_kurus=net.get(user.id, 0),
        members=members,
        simplified=out(simplify(net)),
        pairwise=out(pairwise_debts(ledger.expenses, ledger.payments)),
    )
