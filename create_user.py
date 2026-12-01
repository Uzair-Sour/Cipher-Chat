"""Create an account in the configured database using a hidden password prompt."""

import asyncio
import argparse
import getpass
import warnings

from backend.database import AsyncSessionLocal, engine, init_db
from backend.auth.password import password_policy_error
from backend.services.registration import RegistrationError, add_account


async def create_user(username: str, password: str, is_admin: bool = False):
    await init_db()
    username = username.strip().lower()
    role = "admin" if is_admin else "user"

    async with AsyncSessionLocal() as db:
        try:
            await add_account(db, username, password, role)
            await db.commit()
        except RegistrationError as exc:
            print(f"[!] Error: {exc}")
            return False
        message = "created" if is_admin else "created and pending administrator approval"
        print(f"User '{username}' ({role}) {message}.")
        return True


def main():
    parser = argparse.ArgumentParser(description="Create a new user account for SecureMsg.")
    parser.add_argument("username", help="Username for the new account")
    parser.add_argument("--admin", action="store_true", help="Grant admin role")

    args = parser.parse_args()

    with warnings.catch_warnings():
        warnings.simplefilter("error", getpass.GetPassWarning)
        password = getpass.getpass("Password: ")
        if error := password_policy_error(password):
            parser.error(error)
        if password != getpass.getpass("Confirm password: "):
            parser.error("Passwords did not match.")

    async def run():
        try:
            return await create_user(args.username, password, args.admin)
        finally:
            await engine.dispose()

    if not asyncio.run(run()):
        raise SystemExit(1)


if __name__ == "__main__":
    main()
