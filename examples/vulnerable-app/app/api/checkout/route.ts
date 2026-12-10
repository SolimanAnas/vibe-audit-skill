import Stripe from 'stripe';

const stripe = new Stripe(process.env.STRIPE_SECRET_KEY!);

export async function POST(req: Request) {
  const { items, total } = await req.json();
  const session = await stripe.checkout.sessions.create({
    mode: 'payment',
    line_items: [{ price_data: { currency: 'usd', unit_amount: total, product_data: { name: 'Order' } }, quantity: 1 }],
    success_url: 'https://example.com/success?paid=true',
  });
  return Response.json({ url: session.url, items });
}
