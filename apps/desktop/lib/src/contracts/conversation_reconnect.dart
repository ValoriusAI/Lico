/// Delays between attempts during a conversation host handoff.
Duration conversationReconnectDelay(int failures) =>
    Duration(milliseconds: 50 << failures.clamp(0, 4));
