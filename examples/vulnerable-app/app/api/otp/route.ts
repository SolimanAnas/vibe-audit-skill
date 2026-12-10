import { Resend } from 'resend';

const resend = new Resend(process.env.RESEND_API_KEY);

export async function POST(req: Request) {
  const { email } = await req.json();
  const code = Math.floor(Math.random() * 1000000).toString();
  await resend.emails.send({ from: 'app@example.com', to: email, subject: 'Your code', text: code });
  return Response.json({ ok: true, code });
}
