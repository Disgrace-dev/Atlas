package dev.orbit.jarvis;

import java.io.*;
import java.util.Locale;
import java.util.zip.*;
import java.nio.*;
import java.nio.charset.*;
import javax.xml.parsers.SAXParserFactory;
import org.xml.sax.*;
import org.xml.sax.helpers.DefaultHandler;

public final class DocumentText {
    static final int LIMIT = 6 * 1024 * 1024;
    private static byte[] read(InputStream stream, int max) throws IOException {
        ByteArrayOutputStream data = new ByteArrayOutputStream();
        byte[] buffer = new byte[8192];
        int n;
        while ((n = stream.read(buffer)) != -1) {
            if (data.size() + n > max) throw new IllegalArgumentException("Файл слишком большой. Выберите документ до 6 МБ.");
            data.write(buffer,0,n);
        }
        return data.toByteArray();
    }
    public static String extract(String name, InputStream stream) throws Exception {
        String ext = name.substring(name.lastIndexOf('.')+1).toLowerCase(Locale.ROOT);
        byte[] data = read(stream, LIMIT);
        String value;
        if(ext.equals("docx") || ext.equals("odt") || (ext.equals("dox") && data.length>2 && data[0]==80 && data[1]==75)){
            value = office(data,ext.equals("odt"));
        } else {
            if (!ext.matches("txt|md|markdown|dox|log|csv|tsv|json|xml|yaml|yml|html|css|js|py|dart|java|kt|sql|ini|srt"))
                throw new IllegalArgumentException("Выберите TXT, MD, DOCX, ODT, таблицу CSV или текстовый файл.");
            if(data.length>=2 && ((data[0]==-1 && data[1]==-2)||(data[1]==-1 && data[0]==-2))) {
                value=new String(data,StandardCharsets.UTF_16);
            } else {
                try {value=StandardCharsets.UTF_8.newDecoder().decode(ByteBuffer.wrap(data)).toString();}
                catch(CharacterCodingException e){value=new String(data,Charset.forName("windows-1251"));}
            }
        }
        if(value.indexOf(0)>=0)throw new IllegalArgumentException("Не удалось прочитать файл как текст.");
        value=value.replace("\uFEFF","").trim();
        if(value.isEmpty())throw new IllegalArgumentException("В документе нет текста.");
        if(value.length()>60000)throw new IllegalArgumentException("В документе больше 60 000 символов. Выберите фрагмент.");
        return value;
    }
    static String office(byte[] bytes, boolean odt) throws Exception {
        String target=odt?"content.xml":"word/document.xml";
        try(ZipInputStream zip=new ZipInputStream(new ByteArrayInputStream(bytes))){
            ZipEntry entry;
            int left=16*1024*1024, count=0;
            while((entry=zip.getNextEntry())!=null && ++count<=512){
                byte[] data=read(zip,Math.min(left,8*1024*1024));
                left-=data.length;
                if(!entry.getName().equals(target))continue;
                SAXParserFactory factory=SAXParserFactory.newInstance();
                factory.setNamespaceAware(true);
                XMLReader reader=factory.newSAXParser().getXMLReader();
                reader.setFeature("http://xml.org/sax/features/external-general-entities",false);
                reader.setFeature("http://xml.org/sax/features/external-parameter-entities",false);
                reader.setEntityResolver((pub,sys)->{throw new SAXException("external");});
                String xml=new String(data,StandardCharsets.UTF_8);
                if(xml.contains("<!DOCTYPE") || xml.indexOf(0)>=0)throw new IOException();
                StringBuilder out=new StringBuilder();
                reader.setContentHandler(new DefaultHandler(){
                    int active=0;
                    boolean text(String tag){return odt?tag.equals("p")||tag.equals("h"):tag.equals("t");}
                    public void startElement(String uri,String local,String full,Attributes at){
                        if(text(local))active++;
                        if(local.equals("tab"))out.append('\t');
                        if(local.equals("br")||local.equals("line-break"))out.append('\n');
                    }
                    public void characters(char[] chars,int start,int length){
                        if(active>0)out.append(chars,start,length);
                    }
                    public void endElement(String uri,String local,String full){
                        if(text(local))active--;
                        if(local.equals("p")||local.equals("h"))out.append('\n');
                    }
                });
                reader.parse(new InputSource(new StringReader(xml)));
                return out.toString();
            }
        }
        throw new IllegalArgumentException("Файл повреждён или защищён паролем.");
    }
}
