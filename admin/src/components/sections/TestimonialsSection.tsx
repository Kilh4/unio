import * as React from "react";

/**
 * Testimonials slider: blurred photo backdrop, headline with prev/next arrows, and a track of
 * two-column cards (photo + quote) that slides by one card width per step.
 * Colours and type follow the dashboard palette (see tailwind.css / styles.css).
 * The section is forced to LTR so the translateX slide maths matches the card order inside the RTL page.
 */

const IMG = "https://byqsupply-components.netlify.app/andfold/images";

const slides = [
  {
    intro: "Simone says...",
    quote:
      "Authenticity without performativity is a delicate balance, much like a dance that flows effortlessly. Structure without rigidity allows for creativity to flourish.",
    authorName: "Simone de Beauvoir",
    handle: "@simone.db_1949",
    image: `${IMG}/ArticleThumbnail2.jpeg`,
    imageSrcSet: `${IMG}/Portrait-in-Red-Top-p-500.jpeg 500w, ${IMG}/Portrait-in-Red-Top-p-800.jpeg 800w, ${IMG}/Portrait-in-Red-Top-p-1080.jpeg 1080w, ${IMG}/Portrait-in-Red-Top-p-1600.jpeg 1600w, ${IMG}/ArticleThumbnail2.jpeg 1808w`,
  },
  {
    intro: "Frida says...",
    quote:
      "No hay nada más real que lo que sientes en lo profundo de tu ser. Esta página lo siente todo, cada emoción, cada susurro del alma.",
    authorName: "Simone de Beauvoir",
    handle: "@simone.db_1949",
    image: `${IMG}/MainTestimonial.webp`,
    imageSrcSet: `${IMG}/MainTestimonial.webp 500w, ${IMG}/MainTestimonial.webp 648w`,
  },
  {
    intro: "Zofia says...",
    quote:
      "Gdyby ta strona była osobą, zaprosiłabym ją na jogę, potem na kawę, a potem... zatrudniła na freelansie. No vibe, just trust.",
    authorName: "Zofia Zborowska",
    handle: "@simone.db_1949",
    image: `${IMG}/SliderImage.jpeg`,
    imageSrcSet: `${IMG}/Portrait-in-Silver-Jacket-2-p-500.jpeg 500w, ${IMG}/Portrait-in-Silver-Jacket-2-p-800.jpeg 800w, ${IMG}/Portrait-in-Silver-Jacket-2-p-1080.jpeg 1080w, ${IMG}/Portrait-in-Silver-Jacket-2-p-1600.jpeg 1600w, ${IMG}/Portrait-in-Silver-Jacket-2-p-2000.jpeg 2000w, ${IMG}/SliderImage.jpeg 2400w`,
  },
];

export function TestimonialsSection() {
  const [currentSlide, setCurrentSlide] = React.useState(0);
  const [stepPx, setStepPx] = React.useState(0);
  const trackRef = React.useRef<HTMLDivElement>(null);

  // Heading entrance animation
  const headingRef = React.useRef<HTMLHeadingElement>(null);
  const [headingVisible, setHeadingVisible] = React.useState(false);

  React.useEffect(() => {
    const el = headingRef.current;
    if (!el) return;
    const obs = new IntersectionObserver(
      ([e]) => {
        if (e.isIntersecting) {
          setHeadingVisible(true);
          obs.disconnect();
        }
      },
      { threshold: 0.1 },
    );
    obs.observe(el);
    return () => obs.disconnect();
  }, []);

  // Measure card width for pixel-based translation
  React.useEffect(() => {
    const measure = () => {
      if (!trackRef.current) return;
      const card = trackRef.current.firstElementChild as HTMLElement | null;
      if (!card) return;
      const gap = parseFloat(getComputedStyle(trackRef.current).gap) || 8;
      setStepPx(card.offsetWidth + gap);
    };
    measure();
    window.addEventListener("resize", measure);
    return () => window.removeEventListener("resize", measure);
  }, []);

  const handlePrev = () => setCurrentSlide((s) => Math.max(0, s - 1));
  const handleNext = () => setCurrentSlide((s) => Math.min(slides.length - 1, s + 1));

  return (
    <section dir="ltr" className="relative z-[2] overflow-hidden bg-brand-deep py-[120px] font-sans text-white">
      {/* Blurred background image */}
      <div className="absolute inset-0 flex h-full w-full" style={{ filter: "blur(20px)" }} aria-hidden="true">
        <img
          src={slides[0].image}
          loading="lazy"
          srcSet={slides[0].imageSrcSet}
          sizes="(max-width: 1808px) 100vw, 1808px"
          alt=""
          className="h-full w-full object-cover opacity-40"
        />
      </div>

      {/* Main container */}
      <div className="relative z-[2] mx-auto w-full max-w-[1200px] px-12 max-[991px]:px-8 max-[767px]:px-5">
        {/* Headline + arrows row */}
        <div className="relative mb-20 flex items-start justify-between">
          <div className="flex flex-col items-start gap-8">
            <div className="flex items-center justify-center rounded-lg bg-white/10 px-3 py-2">
              <span className="text-[11px] font-bold uppercase leading-3 tracking-[2px] text-white">Testimonials</span>
            </div>

            <h2
              ref={headingRef}
              className={`m-0 text-[44px] font-semibold leading-[1.1] tracking-tight text-white transition-all duration-700 ease-out max-[767px]:text-[34px] ${
                headingVisible ? "opacity-100 blur-0" : "opacity-0 blur-[20px]"
              }`}
            >
              Soft words,&nbsp;&nbsp;
              <br />
              strong impact
            </h2>
          </div>

          <div className="mt-2 flex flex-shrink-0 items-center gap-4 max-[767px]:hidden">
            <SliderButton onClick={handlePrev} direction="prev" />
            <SliderButton onClick={handleNext} direction="next" />
          </div>
        </div>

        {/* Slider */}
        <div className="relative">
          <div className="overflow-hidden">
            <div
              ref={trackRef}
              className="flex gap-2"
              style={{
                transform: `translateX(-${currentSlide * stepPx}px)`,
                transition: "transform 700ms ease-out",
              }}
            >
              {slides.map((slide, i) => (
                <div key={i} className="w-[90%] flex-shrink-0 max-[767px]:w-[90%] max-[479px]:w-[92%]" aria-hidden={i !== currentSlide}>
                  {/* Card */}
                  <div className="grid w-full grid-cols-[1fr_1.5fr] gap-12 rounded-card bg-surface p-6 text-ink max-[991px]:grid-cols-1 max-[991px]:gap-12">
                    {/* Image */}
                    <div className="flex h-[624px] w-full items-center justify-center overflow-hidden rounded-lg max-[991px]:h-[350px] max-[767px]:hidden">
                      <img
                        src={slide.image}
                        loading="lazy"
                        srcSet={slide.imageSrcSet}
                        sizes="(max-width: 767px) 100vw, (max-width: 991px) 727px, 940px"
                        alt=""
                        className="h-full w-full object-cover"
                      />
                    </div>

                    {/* Right content */}
                    <div className="flex flex-col items-start justify-between gap-12 pb-4 pr-4 pt-4">
                      <div className="flex flex-col items-start justify-start gap-6">
                        <div className="text-base font-bold leading-6 text-brand">{slide.intro}</div>
                        <blockquote className="m-0 text-[30px] font-normal leading-[40px] tracking-tight text-ink max-[767px]:text-[22px] max-[767px]:leading-[30px]">
                          {slide.quote}
                        </blockquote>
                      </div>

                      {/* Author */}
                      <div className="flex items-center gap-4 max-[767px]:mt-5">
                        {/* Avatar: hidden on desktop, shown on mobile where the photo column is hidden */}
                        <div className="hidden h-10 w-10 flex-shrink-0 overflow-hidden rounded-full max-[767px]:block">
                          <img src={slide.image} loading="lazy" srcSet={slide.imageSrcSet} sizes="40px" alt="" className="h-full w-full object-cover" />
                        </div>
                        <div className="flex flex-col">
                          <div className="text-base font-bold leading-6 text-ink">{slide.authorName}</div>
                          <div className="text-base font-normal leading-6 text-muted">{slide.handle}</div>
                        </div>
                      </div>
                    </div>
                  </div>
                </div>
              ))}
            </div>
          </div>

          {/* Mobile dot navigation */}
          <div className="mt-3 hidden items-center justify-center gap-2 max-[767px]:flex">
            {slides.map((_, i) => (
              <button
                key={i}
                type="button"
                aria-label={`Go to testimonial ${i + 1}`}
                aria-current={currentSlide === i}
                onClick={() => setCurrentSlide(i)}
                className="cursor-pointer rounded-full border-none p-0 transition-all duration-300"
                style={{
                  width: currentSlide === i ? "16px" : "8px",
                  height: "8px",
                  backgroundColor: currentSlide === i ? "rgba(255,255,255,0.88)" : "rgba(255,255,255,0.32)",
                }}
              />
            ))}
          </div>
        </div>
      </div>
    </section>
  );
}

function SliderButton({ onClick, direction }: { onClick: () => void; direction: "prev" | "next" }) {
  const [hovered, setHovered] = React.useState(false);
  const [active, setActive] = React.useState(false);

  return (
    <button
      type="button"
      aria-label={direction === "prev" ? "Previous testimonial" : "Next testimonial"}
      onClick={onClick}
      onMouseEnter={() => setHovered(true)}
      onMouseLeave={() => {
        setHovered(false);
        setActive(false);
      }}
      onMouseDown={() => setActive(true)}
      onMouseUp={() => setActive(false)}
      className="flex h-12 w-12 flex-shrink-0 cursor-pointer items-center justify-center rounded-full text-white focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-brand-soft"
      style={{
        border: `1.5px solid ${hovered ? "#ffffff" : "rgba(255,255,255,0.16)"}`,
        backgroundColor: "rgba(255,255,255,0.16)",
        backdropFilter: "blur(16px)",
        WebkitBackdropFilter: "blur(16px)",
        transition: "border-color 0.3s, transform 0.2s",
        transform: active ? "scale(0.9)" : "scale(1)",
      }}
    >
      {direction === "prev" ? (
        <span className="flex w-[11px] items-center justify-center max-[767px]:w-[9px]">
          <svg width="100%" height="100%" viewBox="0 0 11 20" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true">
            <path d="M9.66797 2L1.66797 10L9.66797 18" stroke="currentColor" strokeWidth="1.5" strokeLinecap="square" />
          </svg>
        </span>
      ) : (
        <span className="ml-[3px] flex w-[11px] items-center justify-center max-[767px]:w-[9px]">
          <svg width="100%" height="100%" viewBox="0 0 11 20" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true">
            <path d="M1.33203 18L9.33203 10L1.33203 2" stroke="currentColor" strokeWidth="1.5" strokeLinecap="square" />
          </svg>
        </span>
      )}
    </button>
  );
}

export default TestimonialsSection;
