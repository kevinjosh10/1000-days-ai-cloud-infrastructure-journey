FROM ubuntu:24.04

RUN mkdir -p /opt/demo \
    && dd if=/dev/zero of=/opt/demo/database.bin bs=1M count=100 \
    && echo "Original image file" > /opt/demo/original.txt

CMD ["sleep", "infinity"]
