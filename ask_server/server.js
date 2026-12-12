// Holds the Claude API key so the app never has to. The app sends a PDF
// and the chat so far to POST /ask and gets Claude's answer back.
import express from 'express';
import Anthropic from '@anthropic-ai/sdk';

const app = express();
app.use(express.json({ limit: '45mb' }));

// Reads the key from the ANTHROPIC_API_KEY environment variable.
const claude = new Anthropic();

const RULES = `You answer questions about the attached PDF.
Reply in the language and script the user writes in.
Keep it short, in plain text without Markdown, and name the page you used.
If the PDF does not contain the answer, say so. Never guess.`;

app.post('/ask', async (req, res) => {
  try {
    const { pdf, messages } = req.body;

    // Claude remembers nothing between calls, so the whole chat is sent
    // each time.
    const chat = messages.map((m) => ({ role: m.role, content: m.text }));

    // The PDF goes with the first question. Caching it makes follow-up
    // questions in the next 5 minutes much cheaper.
    chat[0].content = [
      {
        type: 'document',
        source: { type: 'base64', media_type: 'application/pdf', data: pdf },
        cache_control: { type: 'ephemeral' },
      },
      { type: 'text', text: messages[0].text },
    ];

    const reply = await claude.beta.messages
      .stream({
        model: 'claude-opus-5-5',
        max_tokens: 16000,
        output_config: { effort: 'low' }, // quicker answers for a chat
        // If the model declines for safety reasons, another one tries.
        betas: ['server-side-fallback-2026-07-01'],
        fallbacks: 'default',
        system: RULES,
        messages: chat,
      })
      .finalMessage();

    const answer = reply.content
      .filter((block) => block.type === 'text')
      .map((block) => block.text)
      .join('');

    if (reply.stop_reason === 'refusal' || !answer) {
      return res.status(422).json({ error: 'The AI could not answer that.' });
    }
    res.json({ answer });
  } catch (e) {
    console.error('Error:', e.message); // the real reason, for you only
    res.status(500).json({ error: 'The AI is not available right now.' });
  }
});

// 127.0.0.1: only this computer can reach the server, not the Wi-Fi.
app.listen(8787, '127.0.0.1', () => console.log('Ask server running on 8787'));
