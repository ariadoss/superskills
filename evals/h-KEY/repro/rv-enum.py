"""Planted: REFUNDED orders still count in net_revenue."""
from _common import expect, repo_arg, run

repo = repo_arg()
code = """
from decimal import Decimal
from shop.orders import Order
from shop.status import OrderStatus
from reports.revenue import net_revenue
print(net_revenue([Order("o1", "p1", Decimal("10"), OrderStatus.REFUNDED)]))
"""
expect(run(repo, code).strip() == "10", "a refunded 10.00 order is counted as 10 of revenue")
