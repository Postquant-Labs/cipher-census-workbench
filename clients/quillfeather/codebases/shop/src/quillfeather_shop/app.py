"""The shop's web application."""

import json

from flask import Flask, abort, jsonify, request

from . import catalogue, orders
from .webhooks import InvalidSignature, verify_webhook

app = Flask(__name__)


@app.get("/api/bouquets")
def list_bouquets():
    return jsonify([vars(b) for b in catalogue.BOUQUETS.values()])


@app.post("/api/orders")
def place_order():
    body = request.get_json(force=True)
    if catalogue.find(body.get("sku", "")) is None:
        abort(404)
    order_id = orders.place(body["sku"], body["recipient"], body["deliver_on"])
    return jsonify({"id": order_id, "status": "awaiting payment"}), 201


@app.post("/webhooks/petalpay")
def petalpay_webhook():
    signature = request.headers.get("Petalpay-Signature", "")
    try:
        verify_webhook(request.get_data(), signature)
    except InvalidSignature:
        abort(400)
    event = json.loads(request.get_data())
    if event["type"] == "payment.succeeded":
        orders.mark_paid(int(event["order_id"]), event["payment_ref"])
    return "", 204
