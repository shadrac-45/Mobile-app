from __future__ import annotations

import itertools
import json
import os
import uuid
from pathlib import Path
from typing import Any

from locust import HttpUser, between, task

DATA_FILE = Path(os.environ.get("LOADTEST_DATA_FILE", "/mnt/loadtests/loadtest_users.json"))
_DATA: dict[str, Any] = json.loads(DATA_FILE.read_text(encoding="utf-8"))
_USER_CYCLE = itertools.cycle(_DATA["users"])


class EmberBankCustomer(HttpUser):
    """Simulates concurrent Ember Bank customers performing reads and payments."""

    wait_time = between(0.2, 0.8)

    def on_start(self) -> None:
        user = next(_USER_CYCLE)
        self.account_id: str = user["account_id"]
        self.pin: str = user["pin"]
        self.headers = {"Authorization": f"Bearer {user['access_token']}"}
        self.airtel_id: str = _DATA["airtel_id"]

    @task(4)
    def read_profile(self) -> None:
        self.client.get("/v1/me", headers=self.headers, name="GET /v1/me")

    @task(5)
    def read_accounts(self) -> None:
        self.client.get("/v1/accounts", headers=self.headers, name="GET /v1/accounts")

    @task(4)
    def read_transactions(self) -> None:
        self.client.get(
            "/v1/transactions?limit=20",
            headers=self.headers,
            name="GET /v1/transactions",
        )

    @task(2)
    def read_directory(self) -> None:
        self.client.get("/v1/banks", headers=self.headers, name="GET /v1/banks")
        self.client.get("/v1/billers", headers=self.headers, name="GET /v1/billers")

    @task(1)
    def quote_and_confirm_airtime(self) -> None:
        q = self.client.post(
            "/v1/payments/quotes",
            headers=self.headers,
            json={
                "kind": "purchase",
                "account_id": self.account_id,
                "amount_pesewas": 100,
                "network_id": self.airtel_id,
                "phone_number": "0245550101",
            },
            name="POST /v1/payments/quotes",
        )
        if q.status_code != 201:
            return
        quote_id = q.json()["quote_id"]
        idem_headers = {**self.headers, "Idempotency-Key": f"lt-{uuid.uuid4().hex}"}
        self.client.post(
            "/v1/payments/confirm",
            headers=idem_headers,
            json={"quote_id": quote_id, "pin": self.pin},
            name="POST /v1/payments/confirm",
        )
