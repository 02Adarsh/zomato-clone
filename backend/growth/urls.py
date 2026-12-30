from django.urls import path

from . import views

urlpatterns = [
    # Gold / membership
    path("membership/plans/", views.membership_plans, name="membership-plans"),
    path("membership/me/", views.membership_me, name="membership-me"),
    path("membership/subscribe/", views.membership_subscribe, name="membership-subscribe"),
    path("membership/cancel/", views.membership_cancel, name="membership-cancel"),
    # healthy meal subscriptions
    path("meal-plans/", views.meal_plans, name="meal-plans"),
    path("meal-plans/<int:pk>/subscribe/", views.meal_plan_subscribe, name="meal-plan-subscribe"),
    path("meal-plans/subscriptions/<int:pk>/<str:action>/", views.meal_subscription_action,
         name="meal-subscription-action"),
    # dine-out / table booking
    path("dining/venues/", views.dining_venues, name="dining-venues"),
    path("dining/slots/", views.dining_slots, name="dining-slots"),
    path("dining/bookings/", views.table_bookings, name="table-bookings"),
    path("dining/bookings/<int:pk>/cancel/", views.cancel_booking, name="cancel-booking"),
    # gift cards
    path("gift-cards/", views.gift_cards, name="gift-cards"),
    path("gift-cards/redeem/", views.redeem_gift_card, name="redeem-gift-card"),
    # referrals
    path("referral/me/", views.referral_me, name="referral-me"),
    path("referral/apply/", views.referral_apply, name="referral-apply"),
    # support chat
    path("support/tickets/", views.support_tickets, name="support-tickets"),
    path("support/tickets/<int:pk>/", views.support_ticket_detail, name="support-ticket"),
    path("support/tickets/<int:pk>/resolve/", views.resolve_ticket, name="resolve-ticket"),
    # discovery rails
    path("discovery/mind/", views.whats_on_your_mind, name="whats-on-your-mind"),
    path("discovery/budget/", views.budget_meals, name="budget-meals"),
    path("discovery/healthy/", views.healthy_picks, name="healthy-picks"),
    path("discovery/collections/<slug:slug>/", views.collection_detail, name="collection-detail"),
    path("discovery/for-you/", views.for_you, name="for-you"),
]
