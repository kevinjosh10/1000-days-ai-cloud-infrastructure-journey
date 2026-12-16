# Day 290 — Image Architecture, Union Filesystems & OverlayFS

**Track:** Mastering Docker (Day 4/30)  
**Journey:** Day 290 / 1000

## Files

- `overlay-demo/Dockerfile`: Commits a 100 MB `database.bin` and `original.txt` into a read-only lower image layer.
- `labs/overlayfs-cow-lab.sh`: Demonstrates Copy-on-Write (`UpperDir`), whiteout deletion, `docker ps -s`, and cleanup.
