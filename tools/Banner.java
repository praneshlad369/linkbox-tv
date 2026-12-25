import java.awt.*;
import java.awt.font.TextLayout;
import java.awt.geom.*;
import java.awt.image.BufferedImage;
import java.io.File;
import javax.imageio.ImageIO;

/** Draws the TV banner (640x360) and the square icon. Run: java tools/Banner.java <font.ttf> <banner.png> <icon.png> */
public class Banner {
    public static void main(String[] a) throws Exception {
        Font font = Font.createFont(Font.TRUETYPE_FONT, new File(a[0]));
        BufferedImage b = new BufferedImage(640, 360, BufferedImage.TYPE_INT_RGB);
        Graphics2D g = start(b);
        g.scale(2, 2); // drawn on a 320x180 grid
        tv(g);
        text(g, font.deriveFont(36f), "LinkBox TV", 160, 154);
        ImageIO.write(b, "png", new File(a[1]));

        BufferedImage i = new BufferedImage(192, 192, BufferedImage.TYPE_INT_RGB);
        g = start(i);
        g.scale(1.2, 1.2);
        g.translate(-80, 15);
        tv(g);
        ImageIO.write(i, "png", new File(a[2]));
    }

    static Graphics2D start(BufferedImage b) {
        Graphics2D g = b.createGraphics();
        g.setRenderingHint(RenderingHints.KEY_ANTIALIASING, RenderingHints.VALUE_ANTIALIAS_ON);
        g.setRenderingHint(RenderingHints.KEY_STROKE_CONTROL, RenderingHints.VALUE_STROKE_PURE);
        g.setColor(new Color(0x261C4D));
        g.fillRect(0, 0, b.getWidth(), b.getHeight());
        return g;
    }

    static void tv(Graphics2D g) {
        g.setColor(new Color(0xC4B5FD));
        g.setStroke(new BasicStroke(7, BasicStroke.CAP_ROUND, BasicStroke.JOIN_ROUND));
        g.draw(new Line2D.Double(142, 36, 128, 20));
        g.draw(new Line2D.Double(178, 36, 192, 20));
        box(g, 0xC4B5FD, 98, 34, 124, 76, 28);
        box(g, 0xFF8A3D, 110, 46, 46, 24, 8);
        box(g, 0x2DD4BF, 164, 46, 46, 24, 8);
        box(g, 0xFFD166, 110, 74, 46, 24, 8);
        box(g, 0xF472B6, 164, 74, 46, 24, 8);
        g.setColor(new Color(0x261C4D));
        g.fill(new Ellipse2D.Double(141, 53, 38, 38));
        g.setColor(Color.WHITE);
        Path2D p = new Path2D.Double();
        p.moveTo(154, 62);
        p.lineTo(171, 72);
        p.lineTo(154, 82);
        p.closePath();
        g.fill(p);
    }

    static void box(Graphics2D g, int c, double x, double y, double w, double h, double r) {
        g.setColor(new Color(c));
        g.fill(new RoundRectangle2D.Double(x, y, w, h, r, r));
    }

    // Outfit is a variable font and AWT only sees its thinnest weight, so thicken it with a stroke.
    static void text(Graphics2D g, Font f, String s, double cx, double y) {
        TextLayout t = new TextLayout(s, f, g.getFontRenderContext());
        Shape o = t.getOutline(AffineTransform.getTranslateInstance(cx - t.getAdvance() / 2, y));
        g.setColor(Color.WHITE);
        g.fill(o);
        g.setStroke(new BasicStroke(3.2f, BasicStroke.CAP_ROUND, BasicStroke.JOIN_ROUND));
        g.draw(o);
    }
}
