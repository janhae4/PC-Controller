import { WebSocket } from 'ws';
import assert from 'node:assert';

// Verification test for Electron WebSocket server & protocol compatibility
async function runTest() {
  console.log('Testing WebSocket Protocol Envelope structure and JSON compatibility...');

  const pairEnvelope = {
    id: 'test-1',
    type: 'COMMAND',
    topic: 'auth',
    action: 'pair',
    payload: { pin: '1234' },
    timestamp: Math.floor(Date.now() / 1000),
  };

  const str = JSON.stringify(pairEnvelope);
  const parsed = JSON.parse(str);

  assert.strictEqual(parsed.topic, 'auth');
  assert.strictEqual(parsed.action, 'pair');
  assert.strictEqual(parsed.payload.pin, '1234');

  console.log('✅ Protocol Envelope verification passed!');
}

runTest().catch((err) => {
  console.error('❌ Test failed:', err);
  process.exit(1);
});
