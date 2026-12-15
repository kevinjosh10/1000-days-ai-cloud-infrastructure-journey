import signal
import sys
import time


def graceful_shutdown(signum, frame):
    print("SIGTERM received!", flush=True)
    print("Cleaning up application...", flush=True)
    time.sleep(2)
    print("Shutdown completed!", flush=True)
    sys.exit(0)


signal.signal(signal.SIGTERM, graceful_shutdown)

print("Application started!", flush=True)
print("Waiting for requests...", flush=True)

while True:
    time.sleep(1)
