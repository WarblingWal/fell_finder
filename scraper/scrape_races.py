import os
import re
from datetime import datetime, timezone
import requests
from bs4 import BeautifulSoup
import firebase_admin
from firebase_admin import credentials, firestore
from os_grid_converter import grid_ref_to_lat_lon

# 1. Initialize Firebase Admin SDK
KEY_PATH = os.path.join(os.path.dirname(__file__), 'serviceAccountKey.json')
cred = credentials.Certificate(KEY_PATH)
firebase_admin.initialize_app(cred)
db = firestore.client()


def upsert_live_race(race_data: dict):
    """Converts OS Grid Ref to Lat/Lng if needed and upserts into Firestore 'races'."""
    if 'latitude' not in race_data or 'longitude' not in race_data:
        coords = grid_ref_to_lat_lon(race_data.get('osGridRef', ''))
        if not coords:
            print(f"Skipping {race_data['name']}: invalid OS Grid Ref")
            return
        race_data['latitude'], race_data['longitude'] = coords

    race_id = race_data['id']
    db.collection('races').document(race_id).set(race_data, merge=True)
    print(f"Synced live race: {race_data['name']} ({race_data['osGridRef']})")


def seed_north_east_and_lakes_fixtures():
    """Seeds real North East, Cumbria & North Yorkshire fell/trail races using OS Grid Refs."""
    fixtures = [
        {
            'id': 'cheviot-goat-ultra-2027',
            'name': 'The Cheviot Goat Winter Ultra',
            'date': '2027-01-16T06:00:00',
            'county': 'Northumberland',
            'fraCategory': 'AL',
            'distanceKm': 88.5,
            'climbMeters': 3600,
            'osGridRef': 'NT 954 198',
            'entryOnDay': False,
            'entryUrl': 'https://sientries.co.uk',
        },
        {
            'id': 'simonside-cairns-2027',
            'name': 'Simonside Cairns Fell Race',
            'date': '2027-01-24T11:00:00',
            'county': 'Northumberland',
            'fraCategory': 'BM',
            'distanceKm': 17.7,
            'climbMeters': 550,
            'osGridRef': 'NU 058 016',
            'entryOnDay': True,
            'entryUrl': 'https://fellrunner.org.uk',
        },
        {
            'id': 'windy-gyle-fell-race',
            'name': 'Windy Gyle Fell Race',
            'date': '2027-02-07T11:00:00',
            'county': 'Northumberland',
            'fraCategory': 'AL',
            'distanceKm': 24.0,
            'climbMeters': 915,
            'osGridRef': 'NT 878 124',
            'entryOnDay': True,
            'entryUrl': 'https://fellrunner.org.uk',
        },
        {
            'id': 'high-cup-nick-2027',
            'name': 'High Cup Nick Fell Race',
            'date': '2027-02-27T11:30:00',
            'county': 'Cumbria',
            'fraCategory': 'BM',
            'distanceKm': 15.0,
            'climbMeters': 457,
            'osGridRef': 'NY 712 204',
            'entryOnDay': False,
            'entryUrl': 'https://sientries.co.uk',
        },
        {
            'id': 'gisborough-moors-2027',
            'name': 'Gisborough Moors Fell Race',
            'date': '2027-03-14T10:30:00',
            'county': 'North Yorkshire',
            'fraCategory': 'BL',
            'distanceKm': 20.0,
            'climbMeters': 790,
            'osGridRef': 'NZ 614 156',
            'entryOnDay': True,
            'entryUrl': 'https://fellrunner.org.uk',
        },
        {
            'id': 'commondale-clart-2027',
            'name': 'Commondale Clart',
            'date': '2027-03-28T10:30:00',
            'county': 'North Yorkshire',
            'fraCategory': 'BS',
            'distanceKm': 9.0,
            'climbMeters': 260,
            'osGridRef': 'NZ 662 103',
            'entryOnDay': True,
            'entryUrl': 'https://fellrunner.org.uk',
        },
    ]

    for fixture in fixtures:
        upsert_live_race(fixture)


def scrape_sientries_to_staging():
    """Scrapes SiEntries public event listings and stages new candidates in 'pending_review'."""
    url = 'https://sientries.co.uk'
    headers = {'User-Agent': 'FellFinderUK-Bot/1.0 (+https://fellfinder.co.uk)'}

    try:
        resp = requests.get(url, headers=headers, timeout=15)
        resp.raise_for_status()
        soup = BeautifulSoup(resp.text, 'html.parser')

        staged_count = 0
        for link in soup.find_all('a', href=re.compile(r'event\.php\?event_id=\d+')):
            title = link.get_text(strip=True)
            href = link['href']
            if not title or len(title) < 4:
                continue

            event_id_match = re.search(r'event_id=(\d+)', href)
            if not event_id_match:
                continue

            doc_id = f"sientries_{event_id_match.group(1)}"
            full_url = href if href.startswith('http') else f"https://sientries.co.uk{href.lstrip('/')}"

            db.collection('pending_review').document(doc_id).set({
                'source': 'SiEntries',
                'rawTitle': title,
                'entryUrl': full_url,
                'status': 'pending',
                'scrapedAt': datetime.now(timezone.utc).isoformat(),
            }, merge=True)
            staged_count += 1

        print(f"Staged {staged_count} SiEntries candidates into 'pending_review'.")
    except Exception as exc:
        print(f"SiEntries scrape notice (non-fatal): {exc}")


if __name__ == '__main__':
    print("--- Running FellFinder UK Race Ingestion Pipeline ---")
    seed_north_east_and_lakes_fixtures()
    scrape_sientries_to_staging()
    print("--- Done! Check your Firebase Console -> Firestore ---")
