#!/usr/bin/env python3
"""Lets the Plasma shell run without KWin: output_order.py SOCKET OUTPUT

Plasma draws on no screen until the compositor tells it the order of the screens, in KDE's own
Wayland protocol (kde_output_order_v1), which only KWin speaks. This listens on SOCKET (in
XDG_RUNTIME_DIR), passes everything through to WAYLAND_DISPLAY, and adds that one protocol,
answering that OUTPUT is the only screen.
"""
import array
import os
import socket
import struct
import sys
import threading

NAME = 0x7FFF0001  # of our global; compositors count up from 1
INTERFACE = b"kde_output_order_v1"
RUN = os.environ["XDG_RUNTIME_DIR"]


def string(text):
    text += b"\0"
    return struct.pack("=I", len(text)) + text + b"\0" * (-len(text) % 4)


def message(obj, opcode, body=b""):
    return struct.pack("=II", obj, (8 + len(body)) << 16 | opcode) + body


class Client:
    def __init__(self, client, server, output):
        self.client, self.server, self.output = client, server, output
        self.ours = set()  # the client's ids for our protocol
        self.sending = threading.Lock()

    def tell(self, data):
        with self.sending:
            self.client.sendall(data)

    def request(self, obj, opcode, body):
        """What to pass on of one message from the client."""
        whole = message(obj, opcode, body)
        if obj in self.ours:  # its only request: destroy
            self.ours.discard(obj)
            self.tell(message(1, 1, struct.pack("=I", obj)))  # wl_display.delete_id
            return b""
        if obj == 1 and opcode == 1:  # wl_display.get_registry
            registry = struct.unpack("=I", body)[0]
            self.tell(message(registry, 0, struct.pack("=I", NAME) + string(INTERFACE) + struct.pack("=I", 1)))
        elif len(body) > 12 and struct.unpack_from("=I", body)[0] == NAME and INTERFACE in body:  # bind
            new = struct.unpack("=I", body[-4:])[0]
            self.ours.add(new)
            self.tell(message(new, 0, string(self.output)) + message(new, 1))  # output, done
            # The compositor wants every id used, so it gets a wl_display.sync in its place.
            return message(1, 0, struct.pack("=I", new))
        return whole

    def event(self, obj, opcode, body):
        """What to pass on of one message from the compositor: not its answers to our syncs."""
        if obj in self.ours or obj == 1 and opcode == 1 and struct.unpack("=I", body)[0] in self.ours:
            return b""
        return message(obj, opcode, body)

    def pump(self, source, sink):
        """Copies one direction, file descriptors included, until either end closes."""
        rest = b""
        translate = self.request if source is self.client else self.event
        try:
            while True:
                data, anc, _, _ = source.recvmsg(65536, socket.CMSG_SPACE(28 * 4))
                if not data:
                    break
                fds = array.array("i")
                for _, _, part in anc:
                    fds.frombytes(part[: len(part) - len(part) % 4])
                # Whole messages only, so that ours never lands inside another.
                rest += data
                out = b""
                while len(rest) >= 8:
                    obj, word = struct.unpack_from("=II", rest)
                    size = word >> 16
                    if len(rest) < size:
                        break
                    body, rest = rest[8:size], rest[size:]
                    out += translate(obj, word & 0xFFFF, body)
                held = [(socket.SOL_SOCKET, socket.SCM_RIGHTS, fds)] if fds else []
                if sink is self.client:
                    with self.sending:
                        self.send(sink, out, held)
                else:
                    self.send(sink, out, held)
                for fd in fds:
                    os.close(fd)
        except OSError:
            pass
        for end in (self.client, self.server):
            try:
                end.shutdown(socket.SHUT_RDWR)
            except OSError:
                pass

    @staticmethod
    def send(sink, data, held):
        if data or held:
            sent = sink.sendmsg([data], held)
            sink.sendall(data[sent:])


def main():
    path = os.path.join(RUN, sys.argv[1])
    listener = socket.socket(socket.AF_UNIX)
    listener.bind(path)
    listener.listen(64)
    while True:
        client, _ = listener.accept()
        server = socket.socket(socket.AF_UNIX)
        server.connect(os.path.join(RUN, os.environ["WAYLAND_DISPLAY"]))
        c = Client(client, server, sys.argv[2].encode())
        for ends in ((client, server), (server, client)):
            threading.Thread(target=c.pump, args=ends, daemon=True).start()


if __name__ == "__main__":
    main()
