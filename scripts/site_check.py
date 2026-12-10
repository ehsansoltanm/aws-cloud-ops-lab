#!/usr/bin/env python3
"""Site check: is the website up and fast?
Writes the result to a log file.
Exit code 0 = OK, 1 = problem."""

import logging
import sys

import requests

URL = "http://localhost"
TIMEOUT = 5          # max seconds to wait for an answer
SLOW_LIMIT = 1.0     # slower than this = WARNING
LOG_FILE = "/home/ubuntu/logs/site_check.log"

logging.basicConfig(
    filename=LOG_FILE,
    level=logging.INFO,
    format="%(asctime)s %(levelname)s %(message)s",
)


def check_site(url):
    """Return True if the site answers 200, False otherwise."""
    try:
        response = requests.get(url, timeout=TIMEOUT)
    except requests.exceptions.RequestException as error:
        logging.error(f"{url} is not reachable: {error}")
        return False

    seconds = response.elapsed.total_seconds()

    if response.status_code != 200:
        logging.error(f"{url} answered {response.status_code}")
        return False

    if seconds > SLOW_LIMIT:
        logging.warning(f"{url} is slow: {seconds:.2f} s")
    else:
        logging.info(f"{url} OK: {response.status_code} in {seconds:.2f} s")
    return True


if check_site(URL):
    sys.exit(0)
sys.exit(1)
