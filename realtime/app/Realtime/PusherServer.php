<?php

declare(strict_types=1);

namespace App\Realtime;

use Laravel\Reverb\Contracts\Connection;
use Laravel\Reverb\Contracts\WebSocketConnection;
use Laravel\Reverb\Protocols\Pusher\Exceptions\ConnectionLimitExceeded;
use Laravel\Reverb\Protocols\Pusher\Exceptions\InvalidOrigin;
use Laravel\Reverb\Protocols\Pusher\Server;

/**
 * Reverb's Pusher server, with three changes.
 *
 * It keeps a list of the open connections. On a stop Reverb drops them
 * without a close frame. This one closes every connection with Pusher code 4200
 * ("reconnect immediately"), which pusher-js and Laravel Echo answer by
 * connecting again straight away.
 *
 * It closes a connection from an Origin that is not allowed with Pusher code
 * 4009. Reverb (since 1.14) terminates it too, but without a close code.
 *
 * It counts every open connection against the ceiling (REVERB_APP_MAX_CONNECTIONS)
 * and closes the one that is too many with Pusher code 4004. Since 1.14 Reverb
 * counts every open connection too and terminates the one too many, but
 * without a close code; with 4004 pusher-js knows not to reconnect at once.
 */
final class PusherServer extends Server
{
    public const int RECONNECT_IMMEDIATELY = 4200;

    public const int ORIGIN_NOT_ALLOWED = 4009;

    public const int OVER_CAPACITY = 4004;

    /**
     * Its own list, apart from Reverb's ConnectionRegistry (protected $connections since Reverb 1.14).
     *
     * @var array<string, Connection>
     */
    private array $openConnections = [];

    private bool $stopping = false;

    public function open(Connection $connection): void
    {
        if ($this->stopping) {
            $this->closeWithReconnect($connection);

            return;
        }

        try {
            $this->verifyOrigin($connection);
        } catch (InvalidOrigin $exception) {
            $connection->send((string) json_encode($exception->payload()));
            $this->socket($connection)->close(pack('n', self::ORIGIN_NOT_ALLOWED).'Origin not allowed');

            return;
        }

        if ($connection->app()->hasMaxConnectionLimit() && count($this->openConnections) >= $connection->app()->maxConnections()) {
            $connection->send((string) json_encode((new ConnectionLimitExceeded)->payload()));
            $this->socket($connection)->close(pack('n', self::OVER_CAPACITY).'Over connection quota');

            return;
        }

        $this->openConnections[$connection->identifier()] = $connection;

        parent::open($connection);
    }

    public function close(Connection $connection): void
    {
        unset($this->openConnections[$connection->identifier()]);

        parent::close($connection);
    }

    /**
     * Close every open connection with 4200 and refuse new ones. Returns how many were open.
     */
    public function closeAll(): int
    {
        $this->stopping = true;

        foreach ($this->openConnections as $connection) {
            $this->closeWithReconnect($connection);
        }

        return count($this->openConnections);
    }

    public function hasOpenConnections(): bool
    {
        return $this->openConnections !== [];
    }

    private function closeWithReconnect(Connection $connection): void
    {
        $this->socket($connection)->close(pack('n', self::RECONNECT_IMMEDIATELY).'Server is restarting');
    }

    private function socket(Connection $connection): WebSocketConnection
    {
        // Reverb keeps the WebSocket of a connection to itself; read it from inside.
        return (fn (): WebSocketConnection => $this->connection)->call($connection);
    }
}
