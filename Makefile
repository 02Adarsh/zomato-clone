# Zomato Clone — one-stop developer commands
PY ?= python3
FLUTTER ?= flutter

.PHONY: help install migrate seed-dev run test api-test web mobile deploy-web docker clean

help:            ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-14s\033[0m %s\n", $$1, $$2}'

install:         ## Install backend (pip) + mobile (pub) dependencies
	$(PY) -m pip install -r backend/requirements.txt
	cd mobile && $(FLUTTER) pub get

migrate:         ## Apply database migrations
	cd backend && $(PY) manage.py migrate

seed-dev:        ## Explicit local-only development seed (never use in production)
	cd backend && $(PY) manage.py seed_demo

run:             ## Run the Django dev server (API + Flutter web on :8000)
	cd backend && $(PY) manage.py runserver 0.0.0.0:8000

test:            ## Run Django checks + Flutter unit/widget tests
	cd backend && $(PY) manage.py check
	cd mobile && $(FLUTTER) test

api-test:        ## End-to-end API smoke test (30 checks) against the live server
	$(PY) scripts/api_smoke_test.py

web:             ## Build the Flutter web bundle into backend/webapp
	cd mobile && $(FLUTTER) build web --release --web-renderer html --base-href /app/ --dart-define=EMAIL_ONLY_AUTH=true
	rm -rf backend/webapp && cp -r mobile/build/web backend/webapp

mobile:          ## Run the Flutter app on a connected device / emulator
	cd mobile && $(FLUTTER) run --dart-define=EMAIL_ONLY_AUTH=true

docker:          ## Bring the whole stack up with docker compose
	docker compose up --build

clean:           ## Remove caches and build output
	find . -name __pycache__ -type d -prune -exec rm -rf {} +
	rm -rf mobile/build backend/webapp backend/staticfiles
