"""Проверки регистрации, входа, выхода и авторизации API."""


def test_register_duplicate_login_and_login(client):
    payload = {"login": "tester_one", "password": "TestPass123!"}

    registered = client.post("/auth/register", json=payload)
    assert registered.status_code == 201
    assert registered.json()["token_type"] == "bearer"
    assert registered.json()["access_token"]

    duplicate = client.post("/auth/register", json=payload)
    assert duplicate.status_code == 409

    login = client.post("/auth/login", json=payload)
    assert login.status_code == 200
    assert login.json()["access_token"]


def test_logout_revokes_token(client, register_account):
    headers = register_account("tester_logout")

    current_user = client.get("/auth/me", headers=headers)
    assert current_user.status_code == 200
    assert current_user.json()["login"] == "tester_logout"

    logout = client.post("/auth/logout", headers=headers)
    assert logout.status_code == 204

    after_logout = client.get("/auth/me", headers=headers)
    assert after_logout.status_code == 401


def test_private_endpoint_requires_token(client):
    response = client.get("/cars")
    assert response.status_code == 401
