import uuid


def _create(api, owner, name="Ev Arkadaşları"):
    r = api.client.post("/groups", json={"name": name}, headers=api.auth(owner))
    assert r.status_code == 201, r.text
    return r.json()


def test_create_group_makes_creator_owner(api):
    ayse = api.register(name="Ayşe")
    g = _create(api, ayse, "  Kapadokya Gezisi  ")
    assert g["name"] == "Kapadokya Gezisi"
    assert len(g["invite_code"]) == 8
    assert not set(g["invite_code"]) & set("0O1IL")  # karışan karakter yok
    assert [(m["name"], m["role"]) for m in g["members"]] == [("Ayşe", "OWNER")]


def test_join_with_invite_code(api):
    ayse, can = api.register(name="Ayşe"), api.register(name="Can")
    g = _create(api, ayse)

    # Küçük harf ve boşlukla girilen kod da kabul edilir
    r = api.client.post(
        "/groups/join",
        json={"invite_code": f"  {g['invite_code'].lower()} "},
        headers=api.auth(can),
    )
    assert r.status_code == 200
    roles = {m["name"]: m["role"] for m in r.json()["members"]}
    assert roles == {"Ayşe": "OWNER", "Can": "MEMBER"}


def test_join_twice_is_idempotent(api):
    ayse, can = api.register(name="Ayşe"), api.register(name="Can")
    g = _create(api, ayse)
    for _ in range(2):
        r = api.client.post(
            "/groups/join", json={"invite_code": g["invite_code"]}, headers=api.auth(can)
        )
        assert r.status_code == 200
    assert len(r.json()["members"]) == 2


def test_join_invalid_code(api):
    can = api.register()
    r = api.client.post("/groups/join", json={"invite_code": "YANLIS99"}, headers=api.auth(can))
    assert r.status_code == 404


def test_list_shows_only_my_groups_with_counts(api):
    ayse, can, ece = (api.register(name=n) for n in ("Ayşe", "Can", "Ece"))
    ev = _create(api, ayse, "Ev")
    _create(api, ece, "Ece'nin grubu")
    api.client.post("/groups/join", json={"invite_code": ev["invite_code"]}, headers=api.auth(can))

    r = api.client.get("/groups", headers=api.auth(can))
    assert r.status_code == 200
    assert [(g["name"], g["member_count"], g["my_role"]) for g in r.json()] == [
        ("Ev", 2, "MEMBER")
    ]


def test_non_member_cannot_see_group(api):
    """IDOR: grup kimliğini bilen ama üye olmayan kullanıcı grubu göremez."""
    ayse, mallory = api.register(name="Ayşe"), api.register(name="Mallory")
    g = _create(api, ayse)

    r = api.client.get(f"/groups/{g['id']}", headers=api.auth(mallory))
    assert r.status_code == 404
    # Hiç var olmayan grupla aynı yanıt → grubun varlığı sızmaz
    r2 = api.client.get(f"/groups/{uuid.uuid4()}", headers=api.auth(mallory))
    assert r.json() == r2.json()


def test_group_endpoints_require_auth(client):
    assert client.get("/groups").status_code == 401
    assert client.post("/groups", json={"name": "X"}).status_code == 401
    assert client.post("/groups/join", json={"invite_code": "ABCD2345"}).status_code == 401
